defmodule Systems.Alliance.LibraryTest do
  use Mica.DataCase, async: true

  import Systems.Alliance.Factories, only: [insert_alliance: 3]

  alias Frameworks.Builder.LibraryItemModel
  alias Frameworks.Builder.LibraryModel
  alias Mica.Factories
  alias Systems.Alliance
  alias Systems.Org
  alias Systems.Workflow

  setup do
    org = Factories.insert!(:org_node, %{identifier: ["panel", "#{System.unique_integer()}"]})
    liss = insert_alliance(org, "LISS", %{key: "liss-#{System.unique_integer([:positive])}"})
    {:ok, org: org, liss: liss}
  end

  # A template's library: the plain questionnaire block, then a survey-host block per key
  defp library(user, keys) do
    blocks = Enum.map(keys, &Alliance.Public.library_item(&1, "Block #{&1}", "Text #{&1}"))

    %Workflow.Config{
      library: %LibraryModel{
        items: [%LibraryItemModel{id: :questionnaire, type: :alliance_tool, title: "Q"} | blocks]
      }
    }
    |> Alliance.Public.resolve_library_items(user)
    |> then(& &1.library.items)
  end

  defp alliance_items(items), do: Enum.filter(items, &(&1.tool_attrs != %{}))

  defp member(org) do
    user = Factories.insert!(:member)
    :ok = Org.Public.add_member(org, user)
    user
  end

  describe "resolve_library_items/2" do
    test "ties each block to the Alliance with its key, keeping the template's title and text, never the Alliance's name",
         %{org: org, liss: liss} do
      quest = insert_alliance(org, "Quest", %{key: "quest-#{System.unique_integer([:positive])}"})

      items = library(member(org), [liss.key, quest.key])

      liss_id = "alliance_questionnaire_#{liss.id}"
      quest_id = "alliance_questionnaire_#{quest.id}"
      assert [:questionnaire, ^liss_id, ^quest_id] = Enum.map(items, & &1.id)

      liss_title = "Block #{liss.key}"
      liss_text = "Text #{liss.key}"

      assert [
               %LibraryItemModel{
                 special: :questionnaire,
                 type: :alliance_tool,
                 title: ^liss_title,
                 description: ^liss_text,
                 tool_attrs: %{alliance_id: liss_alliance_id}
               },
               %LibraryItemModel{tool_attrs: %{alliance_id: quest_alliance_id}}
             ] = alliance_items(items)

      assert {liss_alliance_id, quest_alliance_id} == {liss.id, quest.id}
      refute Enum.any?(items, &(&1.title =~ "LISS" or &1.title =~ "Quest"))
    end

    test "leaves out a block whose key no Alliance has, and an Alliance no block names",
         %{org: org, liss: liss} do
      _unnamed = insert_alliance(org, "Unnamed", %{})

      assert [%LibraryItemModel{tool_attrs: %{alliance_id: liss_id}}] =
               alliance_items(library(member(org), [liss.key, "no-such-key"]))

      assert liss_id == liss.id
    end

    test "an owner of the Alliance's organisation who isn't a member gets no block, as for the import",
         %{org: org, liss: liss} do
      user = Factories.insert!(:member)
      :ok = Org.Public.assign_owner(org, user)

      assert [] = alliance_items(library(user, [liss.key]))
    end

    test "someone outside the Alliance's organisation gets no block", %{liss: liss} do
      other_org =
        Factories.insert!(:org_node, %{identifier: ["other", "#{System.unique_integer()}"]})

      assert [] = alliance_items(library(member(other_org), [liss.key]))
    end

    test "a member of an archived organisation gets no block", %{org: org, liss: liss} do
      user = member(org)
      {:ok, _} = Org.Public.archive(org)

      assert [] = alliance_items(library(user, [liss.key]))
    end

    test "without a signed-in user, no block", %{liss: liss} do
      assert [%LibraryItemModel{id: :questionnaire}] = library(nil, [liss.key])
    end
  end

  describe "key" do
    test "names one Alliance; Alliances without a key can be many", %{org: org, liss: liss} do
      assert_raise Ecto.ConstraintError, ~r/alliances_key_index/, fn ->
        insert_alliance(org, "Other", %{key: liss.key})
      end

      insert_alliance(org, "First", %{})
      insert_alliance(org, "Second", %{})
    end
  end

  describe "adding the block" do
    test "stores the Alliance, and the task is ready once it has a questionnaire ID",
         %{org: org, liss: liss} do
      user = member(org)
      [block] = alliance_items(library(user, [liss.key]))
      workflow = Factories.insert!(:workflow, %{auth_node: Factories.build(:auth_node)})

      assert {:ok, %{workflow_item: item, tool: tool}} =
               Workflow.Public.add_item(workflow.id, block, :assignment, user)

      liss_id = liss.id
      assert %Alliance.ToolModel{alliance_id: ^liss_id, questionnaire_id: nil} = tool
      assert %{tool_ref: %{special: :questionnaire}} = item
      refute Alliance.Public.ready?(tool)

      {:ok, %{tool: tool}} =
        Alliance.Public.update_tool(tool, :auto_save, %{"questionnaire_id" => "sel1"})

      assert %Alliance.ToolModel{alliance_id: ^liss_id, questionnaire_id: "sel1"} =
               Repo.get!(Alliance.ToolModel, tool.id)

      assert Alliance.Public.ready?(tool)
    end
  end
end
