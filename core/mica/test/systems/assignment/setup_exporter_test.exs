defmodule Systems.Assignment.SetupExporterTest do
  use Mica.DataCase

  alias Mica.Factories
  alias Systems.Alliance
  alias Systems.Assignment
  alias Systems.Manual
  alias Systems.Workflow

  defp load(assignment),
    do: Repo.preload(assignment, Assignment.SetupExporter.preload_graph(), force: true)

  defp metadata(assignment, name \\ "test study"),
    do: assignment |> load() |> Assignment.SetupExporter.metadata(name)

  defp asset_paths(map) do
    map
    |> Jason.encode!()
    |> then(&Regex.scan(~r|"(assets/[^"]+)"|, &1))
    |> Enum.map(&Enum.at(&1, 1))
    |> Enum.sort()
  end

  defp logo_source(assignment) do
    assignment
    |> load()
    |> Assignment.SetupExporter.entries("study", "study_2026")
    |> Enum.find(&(&1[:path] == "study_2026/assets/logo.png"))
    |> Keyword.fetch!(:source)
  end

  defp assert_skipped_logo(logo_url) do
    info = Factories.insert!(:assignment_info, %{logo_url: logo_url})
    assignment = Factories.insert!(:assignment, %{info: info})

    assert {:dynamic, resolve} = logo_source(assignment)
    assert resolve.() == {:error, :external_url}
  end

  defp use_s3_content(public_url \\ "https://cdn.test") do
    original = Application.fetch_env!(:mica, :content)
    on_exit(fn -> Application.put_env(:mica, :content, original) end)

    Application.put_env(:mica, :content,
      backend: Systems.Content.S3,
      public_url: public_url,
      prefix: "content"
    )
  end

  describe "metadata/2 - asset invariant" do
    test "every assets/ path in the metadata has a matching asset entry, and vice versa" do
      info =
        Factories.insert!(:assignment_info, %{
          title: "Title",
          logo_url: "https://example.com/brand/logo.png"
        })

      privacy_doc =
        Factories.insert!(:content_file, %{name: "p.pdf", ref: "https://x.test/p.pdf"})

      assignment =
        Factories.insert!(:assignment, %{info: info, privacy_doc: privacy_doc})

      {map, assets} = metadata(assignment)

      assert asset_paths(map) == assets |> Enum.map(& &1.path) |> Enum.sort()
      assert "assets/logo.png" in asset_paths(map)
      assert "assets/privacy-statement.pdf" in asset_paths(map)
    end
  end

  describe "entries/3" do
    test "produces a manifest Packmatic accepts when the study has assets" do
      info =
        Factories.insert!(:assignment_info, %{
          title: "Title",
          logo_url: "https://example.com/brand/logo.png"
        })

      privacy_doc =
        Factories.insert!(:content_file, %{name: "p.pdf", ref: "https://x.test/p.pdf"})

      assignment = Factories.insert!(:assignment, %{info: info, privacy_doc: privacy_doc})

      entries = assignment |> load() |> Assignment.SetupExporter.entries("study", "study_2026")

      assert %{valid?: true, errors: []} = Packmatic.Manifest.create(entries)
      assert length(entries) == 5
    end

    test "produces a manifest Packmatic accepts when the study has no assets" do
      assignment = Factories.insert!(:assignment, %{info: nil})

      entries = assignment |> load() |> Assignment.SetupExporter.entries("study", "study_2026")

      assert %{valid?: true, errors: []} = Packmatic.Manifest.create(entries)
    end

    test "reads a locally stored asset from disk instead of over HTTP" do
      logo_url = Systems.Content.LocalFS.get_public_url("/tmp/abc_logo.png")
      info = Factories.insert!(:assignment_info, %{logo_url: logo_url})
      assignment = Factories.insert!(:assignment, %{info: info})

      entries = assignment |> load() |> Assignment.SetupExporter.entries("study", "study_2026")
      entry = Enum.find(entries, &(&1[:path] == "study_2026/assets/logo.png"))

      assert {:file, path} = entry[:source]
      assert Path.basename(path) == "abc_logo.png"
    end

    test "skips an asset outside our content storage without fetching it" do
      assert_skipped_logo("https://example.com/brand/logo.png")
    end

    test "skips an asset on another host with our S3 content path" do
      use_s3_content()
      assert_skipped_logo("https://example.com/content/abc.png")
    end

    test "skips an asset on our S3 host outside the content prefix" do
      use_s3_content()
      assert_skipped_logo("https://cdn.test/content-other/abc.png")
    end

    test "skips an asset on a host that starts with our S3 host" do
      use_s3_content()
      assert_skipped_logo("https://cdn.test.example.com/content/abc.png")
    end

    test "nests every entry under the folder" do
      assignment = Factories.insert!(:assignment, %{info: nil})

      entries = assignment |> load() |> Assignment.SetupExporter.entries("study", "study_2026")

      assert Enum.all?(entries, &String.starts_with?(&1[:path], "study_2026/"))
    end

    test "reports skipped assets in the warnings entry, which resolves last" do
      assignment = Factories.insert!(:assignment, %{info: nil})

      entries = assignment |> load() |> Assignment.SetupExporter.entries("study", "study_2026")
      entry = List.last(entries)

      assert entry[:path] == "study_2026/export-warnings.json"

      :ok = Assignment.SetupExporter.record_skipped("study_2026/assets/logo.png", :timeout)

      assert {:ok, {:stream, [json]}} = entry[:source] |> elem(1) |> apply([])

      assert %{"skipped" => [%{"path" => "study_2026/assets/logo.png", "reason" => ":timeout"}]} =
               Jason.decode!(json)
    end

    test "drops the warnings entry when nothing was skipped" do
      assignment = Factories.insert!(:assignment, %{info: nil})

      entry = assignment |> entries() |> List.last()

      assert entry[:path] == "study_2026/export-warnings.json"
      assert {:error, :no_warnings} = entry[:source] |> elem(1) |> apply([])
    end

    test "clears assets skipped by an earlier export in the same process" do
      assignment = Factories.insert!(:assignment, %{info: nil})

      :ok = Assignment.SetupExporter.record_skipped("study_2026/assets/logo.png", :timeout)

      {:ok, _stream} =
        assignment |> load() |> Assignment.SetupExporter.stream("study", "study_2026")

      entry = assignment |> entries() |> List.last()

      assert {:error, :no_warnings} = entry[:source] |> elem(1) |> apply([])
    end

    test "ignores the dropped warnings entry instead of reporting it as a skipped asset" do
      assert Assignment.SetupExporter.record_skipped(
               "study_2026/export-warnings.json",
               :no_warnings
             ) == :ignore

      assignment = Factories.insert!(:assignment, %{info: nil})
      entry = assignment |> entries() |> List.last()

      assert {:error, :no_warnings} = entry[:source] |> elem(1) |> apply([])
    end
  end

  describe "entries/3 - ro-crate" do
    test "resolves after the asset entries, so skipped assets are known" do
      info =
        Factories.insert!(:assignment_info, %{
          logo_url: "https://example.com/brand/logo.png"
        })

      assignment = Factories.insert!(:assignment, %{info: info})

      paths = assignment |> entries() |> Enum.map(& &1[:path])

      assert paths == [
               "study_2026/next-metadata.json",
               "study_2026/assets/logo.png",
               "study_2026/ro-crate-metadata.json",
               "study_2026/export-warnings.json"
             ]
    end
  end

  describe "metadata/2 - unconfigured study" do
    test "emits every key as null and no assets" do
      assignment = Factories.insert!(:assignment, %{info: nil})

      {map, assets} = metadata(assignment)

      assert assets == []
      assert map.branding == %{title: nil, subtitle: nil, logo: nil, header_image: nil}
      assert map.about == nil
      assert map.consent == nil
      assert map.helpdesk == nil
      assert map.privacy_statement_pdf == nil
      assert map.format_version == 1
    end

    test "a nil image_id emits no header image" do
      info = Factories.insert!(:assignment_info, %{image_id: nil})
      assignment = Factories.insert!(:assignment, %{info: info})

      {map, _assets} = metadata(assignment)

      assert map.branding.header_image == nil
    end

    test "a header image is referenced by its remote URL, not bundled" do
      image_id =
        URI.encode_query(%{
          "raw_url" => "https://images.unsplash.com/photo-123",
          "username" => "someone",
          "name" => "Some One",
          "blur_hash" => "abc"
        })

      info = Factories.insert!(:assignment_info, %{image_id: image_id})
      assignment = Factories.insert!(:assignment, %{info: info})

      {%{branding: %{header_image: header_image}}, assets} = metadata(assignment)

      assert String.starts_with?(header_image, "https://images.unsplash.com/photo-123")
      assert assets == []
    end
  end

  describe "metadata/2 - workflow" do
    test "preserves task order regardless of insertion order" do
      assignment = Assignment.Factories.create_assignment_with_multiple_tasks()

      {%{workflow: %{tasks: tasks}}, _assets} = metadata(assignment)

      assert Enum.map(tasks, & &1.title) == ["Task 1", "Task 2"]
    end

    test "serializes an alliance tool as a questionnaire task" do
      assignment = Assignment.Factories.create_assignment_with_multiple_tasks()

      {%{workflow: %{tasks: [task | _]}}, _assets} = metadata(assignment)

      assert %{type: "questionnaire", link: "https://example.org/alliance/123"} = task
    end

    test "serializes a questionnaire at an Alliance with its Alliance and questionnaire ID" do
      assignment = Assignment.Factories.create_assignment_with_multiple_tasks()

      [%{tool_ref: %{alliance_tool: tool}} | _] =
        Workflow.Model.ordered_items(assignment.workflow)

      org = Factories.insert!(:org_node, %{identifier: ["alliance", "export"]})

      alliance =
        Mica.Repo.insert!(%Alliance.Model{
          org: org,
          name: "Quest",
          identity_provider: "centerdata",
          launch_url: "https://quest.example.org/launch",
          audience: "https://quest.example.org",
          issuer: "https://quest.example.org",
          result_jwks_url: "https://quest.example.org/jwks.json"
        })

      tool
      |> Ecto.Changeset.change(alliance_id: alliance.id, questionnaire_id: "sel1", url: nil)
      |> Mica.Repo.update!()

      {%{workflow: %{tasks: [task | _]}}, _assets} = metadata(assignment)

      assert %{type: "questionnaire", alliance: "Quest", questionnaire_id: "sel1"} = task
      refute Map.has_key?(task, :link)
    end

    test "serializes a feldspar tool as a data donation task without bundling the app" do
      assignment = Assignment.Factories.create_assignment_with_feldspar_tool()

      {%{workflow: %{tasks: [task]}}, assets} = metadata(assignment)

      assert %{type: "data_donation", title: "Feldspar Task"} = task
      assert assets == []
    end

    test "a tool type without an explicit clause still produces a task" do
      auth_node = Factories.insert!(:auth_node)
      tool = Factories.insert!(:graphite_tool, %{auth_node: auth_node})
      tool_ref = Factories.insert!(:tool_ref, %{graphite_tool: tool})
      workflow = Factories.insert!(:workflow, %{})

      Factories.insert!(:workflow_item, %{
        workflow: workflow,
        tool_ref: tool_ref,
        title: "Benchmark",
        position: 0
      })

      assignment = Factories.insert!(:assignment, %{workflow: workflow})

      {%{workflow: %{tasks: [task]}}, _assets} = metadata(assignment)

      assert %{type: "graphite", title: "Benchmark"} = task
    end

    test "bundles an uploaded manual page image stored as encoded image info" do
      image =
        Jason.encode!(%{
          url: "https://x.test/uploads/step.png",
          width: 100,
          height: 50,
          blur_hash: "abc"
        })

      assignment = assignment_with_manual_page(image)

      {%{workflow: %{tasks: [task]}}, assets} = metadata(assignment)

      assert %{chapters: [%{pages: [%{image: "assets/instruction-step-1-1-1.png"}]}]} = task

      assert [
               %{
                 path: "assets/instruction-step-1-1-1.png",
                 url: "https://x.test/uploads/step.png"
               }
             ] =
               assets
    end

    test "bundles a manual page image stored as a plain url" do
      assignment = assignment_with_manual_page("https://x.test/uploads/step.jpg")

      {_map, assets} = metadata(assignment)

      assert [%{url: "https://x.test/uploads/step.jpg"}] = assets
    end
  end

  defp assignment_with_manual_page(image) do
    manual_tool = Manual.Factories.create_manual_tool(1, 1, Factories.insert!(:auth_node))
    %{chapters: [%{pages: [page]}]} = manual_tool.manual
    Repo.update!(Ecto.Changeset.change(page, image: image))

    tool_ref = Factories.insert!(:tool_ref, %{manual_tool: manual_tool})
    workflow = Factories.insert!(:workflow, %{})

    Factories.insert!(:workflow_item, %{
      workflow: workflow,
      tool_ref: tool_ref,
      title: "Manual",
      position: 0
    })

    Factories.insert!(:assignment, %{workflow: workflow})
  end

  defp entries(assignment, name \\ "study"),
    do: assignment |> load() |> Assignment.SetupExporter.entries(name, "study_2026")
end
