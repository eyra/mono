defmodule Systems.Feldspar.ToolViewBuilderTest do
  use Mica.DataCase

  alias Systems.Feldspar

  describe "view_model/2" do
    setup do
      tool = Factories.insert!(:feldspar_tool, %{archive_ref: "https://example.com/app"})

      %{tool: tool}
    end

    test "builds app_view with correct URL format", %{tool: tool} do
      assigns = build_assigns("Test App", :test_icon)

      vm = Feldspar.ToolViewBuilder.view_model(tool, assigns)

      # URL should append /index.html to archive_ref
      assert vm.app_view.options[:url] == "#{tool.archive_ref}/index.html"
    end

    test "handles nil icon", %{tool: tool} do
      assigns = build_assigns("Title", nil)
      vm = Feldspar.ToolViewBuilder.view_model(tool, assigns)
      assert vm.icon == nil
    end

    test "normalizes string icon to lowercase", %{tool: tool} do
      # Mixed case icon (as might be stored in database)
      assigns = build_assigns("Title", "TikTok")
      vm = Feldspar.ToolViewBuilder.view_model(tool, assigns)
      assert vm.icon == "tiktok"

      # Already lowercase
      assigns = build_assigns("Title", "apple")
      vm = Feldspar.ToolViewBuilder.view_model(tool, assigns)
      assert vm.icon == "apple"

      # All uppercase
      assigns = build_assigns("Title", "INSTAGRAM")
      vm = Feldspar.ToolViewBuilder.view_model(tool, assigns)
      assert vm.icon == "instagram"
    end
  end

  describe "fill" do
    setup do
      tool = Factories.insert!(:feldspar_tool, %{archive_ref: "https://example.com/app"})
      %{tool: tool}
    end

    test "in a modal the app fills the modal body", %{tool: tool} do
      assigns =
        build_assigns("Test App", nil)
        |> Map.put(:live_nest, %{modal: %LiveNest.Modal{style: :max}})

      vm = Feldspar.ToolViewBuilder.view_model(tool, assigns)

      assert {true, true} == {vm.fill?, vm.app_view.options[:fill]}
    end

    test "outside a modal the app sets its own height", %{tool: tool} do
      vm = Feldspar.ToolViewBuilder.view_model(tool, build_assigns("Test App", nil))

      assert {false, false} == {vm.fill?, vm.app_view.options[:fill]}
    end
  end

  describe "participant_task" do
    setup do
      tool = Factories.insert!(:feldspar_tool, %{archive_ref: "https://example.com/app"})
      %{tool: tool}
    end

    test "is nil when the host has none", %{tool: tool} do
      vm = Feldspar.ToolViewBuilder.view_model(tool, build_assigns("Test App", nil))

      assert vm.app_view.options[:participant_task] == nil
    end
  end

  describe "start text" do
    setup do
      %{tool: Factories.insert!(:feldspar_tool, %{archive_ref: "https://example.com/app"})}
    end

    # Italian addresses the participant with "tu", like the recovery box on the same screen
    test "in Italian addresses the participant informally", %{tool: tool} do
      vm =
        Gettext.with_locale(MicaWeb.Gettext, "it", fn ->
          Feldspar.ToolViewBuilder.view_model(tool, build_assigns("Title", nil))
        end)

      assert vm.description =~ "Stai per completare alcuni passaggi per donare i tuoi dati."
      assert vm.description =~ "puoi visualizzare i dati"
    end
  end

  describe "recovery after an unfinished attempt" do
    setup do
      tool = Factories.insert!(:feldspar_tool, %{archive_ref: "https://example.com/app"})
      %{tool: tool, report: %{assignment_id: 1, workflow_item_id: 2, crew_task_id: 3, user_id: 4}}
    end

    test "with a report, the warning box with both texts and Report", %{
      tool: tool,
      report: report
    } do
      vm = Feldspar.ToolViewBuilder.view_model(tool, unfinished(report, false))

      assert %{
               report?: true,
               reported?: false,
               title: "Something went wrong",
               narrow_description: "Your device may have run out of memory." <> _,
               wide_description: "If this keeps happening, report it" <> _,
               cta_label: "Report"
             } = vm.recovery
    end

    test "after Report, the confirmation without Report", %{tool: tool, report: report} do
      vm = Feldspar.ToolViewBuilder.view_model(tool, unfinished(report, true))

      assert %{report?: true, reported?: true, title: "Thank you for your report"} = vm.recovery
      refute Map.has_key?(vm.recovery, :cta_label)
    end

    test "without a report (flag off), the box with Support", %{tool: tool} do
      vm = Feldspar.ToolViewBuilder.view_model(tool, unfinished(nil, false))

      refute Map.has_key?(vm.recovery, :report?)
      assert %{cta_action: %{type: :http_get, to: "mailto:support@example.org"}} = vm.recovery
    end

    defp unfinished(report, reported?) do
      build_assigns("Title", nil)
      |> put_in([:recovery, :report], report)
      |> Map.merge(%{unfinished_attempt?: true, reported?: reported?})
    end
  end

  describe "upload_context participant" do
    setup do
      tool = Factories.insert!(:feldspar_tool, %{archive_ref: "https://example.com/app"})
      %{tool: tool}
    end

    test "participant is included in upload_context when provided", %{tool: tool} do
      # participant is a declared dependency of Feldspar.ToolView
      # CrewTaskListViewBuilder computes it and passes through context
      assigns =
        build_assigns("Test App", :tiktok)
        |> Map.merge(%{
          assignment_id: 123,
          workflow_item_id: 456,
          participant: "user_public_id_abc123"
        })

      vm = Feldspar.ToolViewBuilder.view_model(tool, assigns)

      upload_context = vm.app_view.options[:upload_context]

      filename = Feldspar.DataDonationFolder.filename(stringify_keys(upload_context))
      assert filename =~ "participant=user_public_id_abc123"
    end
  end

  # Helper functions
  defp build_assigns(title, icon) do
    %{
      title: title,
      icon: icon,
      recovery: %{
        scope: "opaque-execution-scope",
        on_entry: :check,
        support_url: "mailto:support@example.org"
      }
    }
  end

  defp stringify_keys(map) do
    Map.new(map, fn {k, v} -> {to_string(k), v} end)
  end
end
