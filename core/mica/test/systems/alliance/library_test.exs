defmodule Systems.Alliance.LibraryTest do
  use Mica.DataCase, async: true

  import Systems.Alliance.Factories, only: [insert_alliance: 2]

  alias Frameworks.Builder.LibraryItemModel
  alias Mica.Factories
  alias Systems.Alliance
  alias Systems.Assignment
  alias Systems.Org
  alias Systems.Workflow

  setup do
    org = Factories.insert!(:org_node, %{identifier: ["panel", "#{System.unique_integer()}"]})
    liss = insert_alliance(org, "LISS")
    {:ok, org: org, liss: liss}
  end

  defp library(user, template \\ :questionnaire) do
    template
    |> Assignment.Private.get_template()
    |> Assignment.Template.workflow_config()
    |> Alliance.Public.add_library_items(user)
    |> then(& &1.library.items)
  end

  defp alliance_items(items), do: Enum.filter(items, &(&1.tool_attrs != %{}))

  defp insert_test_host(org, name) do
    host = "https://eyra-reference.fly.dev/php/survey/#{System.unique_integer([:positive])}"

    Mica.Repo.insert!(%Alliance.Model{
      org: org,
      name: name,
      identity_provider: "google",
      launch_url: "#{host}/launch",
      audience: host,
      issuer: host,
      result_jwks_url: "#{host}/jwks.json"
    })
  end

  describe "add_library_items/2" do
    test "a member of the Alliance's organisation gets one block per Alliance, after the questionnaire",
         %{org: org, liss: liss} do
      quest = insert_alliance(org, "Quest")
      user = Factories.insert!(:member)
      :ok = Org.Public.add_member(org, user)

      items = library(user)

      assert [:manual, :questionnaire, liss_id, quest_id] = Enum.map(items, & &1.id)
      assert liss_id == "alliance_questionnaire_#{liss.id}"
      assert quest_id == "alliance_questionnaire_#{quest.id}"

      assert [
               %LibraryItemModel{
                 special: :questionnaire,
                 type: :alliance_tool,
                 title: "Questionnaire (integrated)",
                 tool_attrs: %{alliance_id: liss_alliance_id}
               },
               %LibraryItemModel{title: "Questionnaire (integrated)"}
             ] = alliance_items(items)

      assert liss_alliance_id == liss.id
    end

    test "an owner of the Alliance's organisation who isn't a member gets no block, as for the import",
         %{org: org} do
      user = Factories.insert!(:member)
      :ok = Org.Public.assign_owner(org, user)

      assert [] = alliance_items(library(user))
    end

    test "someone outside the Alliance's organisation gets no block" do
      user = Factories.insert!(:member)

      other_org =
        Factories.insert!(:org_node, %{identifier: ["other", "#{System.unique_integer()}"]})

      :ok = Org.Public.add_member(other_org, user)

      assert [] = alliance_items(library(user))
    end

    test "a member of an archived organisation gets no block", %{org: org} do
      user = Factories.insert!(:member)
      :ok = Org.Public.add_member(org, user)
      {:ok, _} = Org.Public.archive(org)

      assert [] = alliance_items(library(user))
    end

    test "a template without a questionnaire block gets no Alliance block", %{org: org} do
      user = Factories.insert!(:member)
      :ok = Org.Public.add_member(org, user)

      assert [] = alliance_items(library(user, :benchmark_challenge))
    end

    test "the block never shows the Alliance's name; Eyra's test survey host gets its own fixed block",
         %{org: org, liss: liss} do
      test_host = insert_test_host(org, "Reference survey host")
      user = Factories.insert!(:member)
      :ok = Org.Public.add_member(org, user)

      items = alliance_items(library(user))

      assert %LibraryItemModel{
               title: "Questionnaire (test)",
               description: "A test questionnaire for Eyra: try out the full participant flow."
             } = Enum.find(items, &(&1.tool_attrs == %{alliance_id: test_host.id}))

      assert %LibraryItemModel{
               title: "Questionnaire (integrated)",
               description:
                 "A questionnaire at a survey host connected to Next: you only fill in its questionnaire ID."
             } = Enum.find(items, &(&1.tool_attrs == %{alliance_id: liss.id}))

      for item <- items do
        refute item.title =~ "LISS" or item.title =~ "Reference survey host"
        refute item.description =~ "LISS" or item.description =~ "Reference survey host"
      end
    end
  end

  describe "test_host?/1" do
    test "only an https launch URL on eyra-reference.fly.dev itself, in any letter case",
         %{org: org} do
      assert Alliance.Public.test_host?(insert_test_host(org, "Test"))

      assert Alliance.Public.test_host?(%Alliance.Model{
               launch_url: "https://EYRA-Reference.fly.dev/php/survey/launch"
             })

      for launch_url <- [
            "http://eyra-reference.fly.dev/php/survey/launch",
            "https://eyra-reference.fly.dev.example.org/launch",
            "https://other.fly.dev/launch",
            "https://example.org/eyra-reference.fly.dev/launch"
          ] do
        refute Alliance.Public.test_host?(%Alliance.Model{launch_url: launch_url}), launch_url
      end
    end
  end

  describe "adding the block" do
    test "stores the Alliance, and the task is ready once it has a questionnaire ID",
         %{org: org, liss: liss} do
      user = Factories.insert!(:member)
      :ok = Org.Public.add_member(org, user)
      [block] = alliance_items(library(user))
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
