defmodule Mica.ToolsPreloadTest do
  use Mica.DataCase, async: false

  alias Systems.Alliance
  alias Systems.Document
  alias Systems.Workflow
  alias Systems.Workflow.ToolRefModel

  defp ref(tool_key, tool) do
    %{id: id} = Factories.insert!(:tool_ref, %{tool_key => tool})
    Repo.get!(ToolRefModel, id)
  end

  defp alliance_ref, do: ref(:alliance_tool, Factories.insert!(:alliance_tool))

  describe "Mica.Repo.preload/3 with ToolRefModel.preload_graph/1" do
    test ":down loads the tool with its own graph" do
      %{id: ref_id} = ref = alliance_ref()

      assert %ToolRefModel{id: ^ref_id, tool: %Alliance.ToolModel{auth_node: %{id: _}}} =
               Repo.preload(ref, ToolRefModel.preload_graph(:down))
    end

    test ":tool loads the tool record only" do
      ref = alliance_ref()

      assert %ToolRefModel{tool: %Alliance.ToolModel{auth_node: %Ecto.Association.NotLoaded{}}} =
               Repo.preload(ref, ToolRefModel.preload_graph(:tool))
    end

    test "loads the tools of refs nested in loaded associations" do
      workflow = Factories.insert!(:workflow, %{})
      document = Factories.insert!(:document_tool)
      alliance = Factories.insert!(:alliance_tool)

      for {tool_ref, position} <- [
            {Factories.insert!(:tool_ref, %{document_tool: document}), 0},
            {Factories.insert!(:tool_ref, %{alliance_tool: alliance}), 1}
          ] do
        Factories.insert!(:workflow_item, %{
          workflow: workflow,
          tool_ref: tool_ref,
          position: position
        })
      end

      %{items: items} =
        Repo.get!(Workflow.Model, workflow.id)
        |> Repo.preload(Workflow.Model.preload_graph(:down))

      tools = items |> Enum.sort_by(& &1.position) |> Enum.map(&ToolRefModel.tool(&1.tool_ref))

      assert [%Document.ToolModel{id: document_id}, %Alliance.ToolModel{id: alliance_id}] = tools
      assert {document_id, alliance_id} == {document.id, alliance.id}
    end

    test "loads one query per tool type, however many refs" do
      refs = for _ <- 1..3, do: ref(:document_tool, Factories.insert!(:document_tool))
      refs = [alliance_ref() | refs]

      sources = count_sources(fn -> Repo.preload(refs, ToolRefModel.preload_graph(:tool)) end)

      assert sources["document_tools"] == 1
      assert sources["alliance_tools"] == 1
    end

    test "a ref of none or of an unknown type gets no tool" do
      ref = ref(:document_tool, Factories.insert!(:document_tool))

      for {type, id} <- [{"none", nil}, {"no_such_tool", ref.tool_id}] do
        Repo.query!("UPDATE tool_refs SET tool_type = $1, tool_id = $2 WHERE id = $3", [
          type,
          id,
          ref.id
        ])

        loaded =
          Repo.get!(ToolRefModel, ref.id) |> Repo.preload(ToolRefModel.preload_graph(:down))

        assert %ToolRefModel{tool: nil} = loaded
        assert ToolRefModel.tool(loaded) == nil
      end
    end

    test "a ref just inserted knows its type and id, so its tool loads without a reload" do
      %{id: tool_id} = tool = Factories.insert!(:alliance_tool)
      ref = Factories.insert!(:tool_ref, %{alliance_tool: tool})

      assert %ToolRefModel{tool_type: :alliance, tool_id: ^tool_id} = ref

      assert %ToolRefModel{tool: %Alliance.ToolModel{id: ^tool_id}} =
               Repo.preload(ref, ToolRefModel.preload_graph(:tool))
    end

    test "force: true reloads a loaded tool, as Ecto reloads a loaded association" do
      %{tool: %Alliance.ToolModel{id: tool_id}} =
        ref = Repo.preload(alliance_ref(), ToolRefModel.preload_graph(:tool))

      Repo.query!("UPDATE alliance_tools SET url = 'https://changed.test' WHERE id = $1", [
        tool_id
      ])

      assert %ToolRefModel{tool: %Alliance.ToolModel{url: url}} =
               Repo.preload(ref, ToolRefModel.preload_graph(:tool))

      refute url == "https://changed.test"

      assert %ToolRefModel{tool: %Alliance.ToolModel{url: "https://changed.test"}} =
               Repo.preload(ref, ToolRefModel.preload_graph(:tool), force: true)
    end

    test "a tool loaded as a record gets its graph from a later :down preload" do
      ref = Repo.preload(alliance_ref(), ToolRefModel.preload_graph(:tool))

      assert %ToolRefModel{tool: %Alliance.ToolModel{auth_node: %Ecto.Association.NotLoaded{}}} =
               ref

      assert %ToolRefModel{tool: %Alliance.ToolModel{auth_node: %{id: _}}} =
               Repo.preload(ref, ToolRefModel.preload_graph(:down))
    end

    test "a tool entry other than :down or :record reaches Ecto, which rejects it" do
      ref = alliance_ref()

      assert_raise ArgumentError, ~r/does not have association or embed :tool/, fn ->
        Repo.preload(ref, tool: [:auth_node])
      end
    end

    test "a graph without a tool entry leaves the tool unloaded" do
      ref = alliance_ref()
      assert %ToolRefModel{tool: :not_loaded} = Repo.preload(ref, [:workflow_item])
    end
  end

  test "a query's preload: rejects the tool entry, so a tool is never loaded there" do
    %{id: id} = alliance_ref()

    assert_raise ArgumentError, ~r/does not have association or embed :tool/, fn ->
      from(t in ToolRefModel, preload: ^ToolRefModel.preload_graph(:down)) |> Repo.get!(id)
    end
  end

  test "reading a tool that was never loaded fails the test" do
    ref = alliance_ref()

    assert_raise ArgumentError, ~r/was not loaded/, fn -> ToolRefModel.tool(ref) end
  end

  defp count_sources(fun) do
    handler = "tools-preload-test-#{System.unique_integer([:positive])}"
    test_pid = self()

    :telemetry.attach(
      handler,
      [:mica, :repo, :query],
      fn _event, _measurements, %{source: source}, _ -> send(test_pid, {:source, source}) end,
      nil
    )

    try do
      fun.()
    after
      :telemetry.detach(handler)
    end

    collect_sources(%{})
  end

  defp collect_sources(acc) do
    receive do
      {:source, source} -> collect_sources(Map.update(acc, source, 1, &(&1 + 1)))
    after
      0 -> acc
    end
  end
end
