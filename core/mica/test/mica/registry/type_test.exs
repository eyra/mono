defmodule Mica.Registry.TypeTest do
  # `Mica.SaaS.put_composition/1` changes the composition for every process.
  use Mica.DataCase, async: false

  alias Mica.ProjectItem.Type, as: ItemType
  alias Mica.Tool.Type, as: ToolType
  alias Systems.Workflow

  defp retire(parts) do
    previous = Mica.SaaS.put_composition(parts)
    on_exit(fn -> Mica.SaaS.put_composition(previous) end)
  end

  describe "cast/1" do
    test "an atom or a string that names a registered type casts to the atom" do
      assert ToolType.cast(:feldspar) == {:ok, :feldspar}
      assert ToolType.cast("feldspar") == {:ok, :feldspar}
      assert ItemType.cast(:storage_endpoint) == {:ok, :storage_endpoint}
      assert ItemType.cast("storage_endpoint") == {:ok, :storage_endpoint}
    end

    test "an unknown name, the reserved none, a retired type and other values are errors" do
      retire(retired_tools: [:old_tool], retired_project_items: [:old_item])

      for value <- [:graphite, "graphite", :none, "none", :old_tool, "old_tool", 1, %{}] do
        assert ToolType.cast(value) == :error, inspect(value)
      end

      for value <- [:none, "none", :old_item, "old_item", :feldspar] do
        assert ItemType.cast(value) == :error, inspect(value)
      end
    end
  end

  test "dump/1 writes the name" do
    assert ToolType.dump(:feldspar) == {:ok, "feldspar"}
    assert ToolType.dump("none") == {:ok, "none"}
    assert ItemType.dump(:storage_endpoint) == {:ok, "storage_endpoint"}
    assert ToolType.dump(1) == :error
  end

  describe "load/1" do
    test "a registered name loads as its atom" do
      assert ToolType.load("feldspar") == {:ok, :feldspar}
      assert ItemType.load("assignment") == {:ok, :assignment}
    end

    test "none, a retired name and an unknown name load as strings" do
      retire(retired_tools: [:old_tool], retired_project_items: [:old_item])

      assert ToolType.load("none") == {:ok, "none"}
      assert ToolType.load("old_tool") == {:ok, "old_tool"}
      assert ToolType.load("graphite") == {:ok, "graphite"}
      assert ItemType.load("none") == {:ok, "none"}
      assert ItemType.load("old_item") == {:ok, "old_item"}
    end

    test "a stored name never creates an atom" do
      name = "registry_type_test_#{System.unique_integer([:positive])}"

      assert ToolType.load(name) == {:ok, name}
      assert ItemType.load(name) == {:ok, name}
      assert_raise ArgumentError, fn -> String.to_existing_atom(name) end
    end
  end

  describe "a tool ref's tool_type" do
    setup do
      %{id: id} = Factories.insert!(:tool_ref, %{document_tool: Factories.build(:document_tool)})
      %{id: id}
    end

    test "loads the registered type as its atom", %{id: id} do
      assert %{tool_type: :document} = Repo.get!(Workflow.ToolRefModel, id)
    end

    test "loads none, a retired name and an unknown name as strings", %{id: id} do
      retire(retired_tools: [:old_tool])

      for name <- ["old_tool", "no_such_tool"] do
        Repo.query!("UPDATE tool_refs SET tool_type = $1 WHERE id = $2", [name, id])
        assert %{tool_type: ^name} = Repo.get!(Workflow.ToolRefModel, id)
      end

      Repo.query!("UPDATE tool_refs SET tool_type = 'none', tool_id = NULL WHERE id = $1", [id])
      assert %{tool_type: "none", tool_id: nil} = Repo.get!(Workflow.ToolRefModel, id)
    end
  end
end
