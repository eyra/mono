defmodule Next.Systems.Study.TemplatesTest do
  # The Eyra organisation's identifier is unique, and the migrations seed it: one test at
  # a time
  use Mica.DataCase, async: false

  import Systems.Alliance.Factories, only: [insert_alliance: 2, insert_alliance: 3]

  alias Frameworks.Builder.LibraryItemModel
  alias Next.Systems.Study
  alias Systems.Assignment
  alias Systems.Org
  alias Systems.Project

  defp creator(attrs \\ %{}), do: Factories.insert!(:creator, attrs)

  defp confirmed(email),
    do: creator(%{email: email, confirmed_at: NaiveDateTime.utc_now(:second)})

  defp offered?(template, user),
    do: Enum.any?(Project.ItemTemplates.labels_for(user), &(&1.id == template))

  defp create(template, user) do
    %{root: root} = Factories.insert!(:project, %{name: "Project"})
    Project.Assembly.create_item(template, "Study", root, user)
  end

  defp assert_created(template, user) do
    assert offered?(template, user)
    assert {:ok, %{project_item: %{id: id}}} = create(template, user)

    assert %{assignment: %Assignment.Model{special: ^template}} =
             Project.Public.get_item!(id, Project.ItemModel.preload_graph(:down))
  end

  defp assert_refused(template, user) do
    refute offered?(template, user)
    assert {:error, :not_allowed} = create(template, user)
  end

  test "Next registers both templates" do
    assert Assignment.TemplateExtension.get(:centerdata_study) == Study.CenterdataTemplate
    assert Assignment.TemplateExtension.get(:eyra_study) == Study.EyraTemplate
    assert Project.ItemTemplates.name(:centerdata_study) == "Centerdata study"
    assert Project.ItemTemplates.name(:eyra_study) == "Eyra study"
  end

  describe "Centerdata study" do
    defp signed_in_with_centerdata(user) do
      Repo.insert!(%Systems.Account.Auth.Centerdata.UserModel{user: user, sub: "sub-#{user.id}"})
      user
    end

    test "a researcher who signed in with Centerdata can create it, without Panl or organisation" do
      user = signed_in_with_centerdata(creator())

      refute Systems.Pool.Public.researcher?(:panl, user)
      assert_created(:centerdata_study, user)
    end

    test "a researcher who never signed in with Centerdata can't" do
      assert_refused(:centerdata_study, creator())
    end

    test "a member of an organisation with a Centerdata survey host can't without the sign-in" do
      org = Factories.insert!(:org_node, %{identifier: ["panel", "#{System.unique_integer()}"]})
      _liss = insert_alliance(org, "LISS")
      member = creator()
      :ok = Org.Public.add_member(org, member)

      assert_refused(:centerdata_study, member)
    end

    test "its library offers Quest, at the Alliance with key centerdata-quest of the user's organisation" do
      org = Factories.insert!(:org_node, %{identifier: ["panel", "#{System.unique_integer()}"]})
      quest = insert_alliance(org, "Centerdata internal name", %{key: "centerdata-quest"})
      member = signed_in_with_centerdata(creator())
      :ok = Org.Public.add_member(org, member)

      alliance_id = quest.id

      assert [
               %LibraryItemModel{id: :manual},
               %LibraryItemModel{id: :questionnaire},
               %LibraryItemModel{
                 title: "Quest",
                 description:
                   "A questionnaire in Centerdata's Quest: you only fill in its questionnaire ID.",
                 tool_attrs: %{alliance_id: ^alliance_id}
               }
             ] = library(:centerdata_study, member)
    end

    test "its library has no Quest block without an Alliance with that key" do
      org = Factories.insert!(:org_node, %{identifier: ["panel", "#{System.unique_integer()}"]})
      _other = insert_alliance(org, "Quest", %{key: "eyra-reference"})
      member = signed_in_with_centerdata(creator())
      :ok = Org.Public.add_member(org, member)

      assert [%LibraryItemModel{id: :manual}, %LibraryItemModel{id: :questionnaire}] =
               library(:centerdata_study, member)
    end
  end

  describe "survey-host blocks" do
    setup do
      org = Factories.insert!(:org_node, %{identifier: ["panel", "#{System.unique_integer()}"]})
      _quest = insert_alliance(org, "Quest", %{key: "centerdata-quest"})
      _test = insert_alliance(org, "Test", %{key: "eyra-reference"})
      member = creator()
      :ok = Org.Public.add_member(org, member)
      %{member: member}
    end

    test "only the two study templates offer them", %{member: member} do
      ids =
        Assignment.Templates.values() ++ Enum.map(Assignment.TemplateExtension.all(), & &1.id())

      offering =
        for id <- ids, Enum.any?(library(id, member), &(&1.tool_attrs != %{})), do: id

      assert Enum.sort(offering) == [:centerdata_study, :eyra_study]
    end
  end

  defp library(template, user) do
    template
    |> Assignment.Private.get_template()
    |> Assignment.Private.workflow_config(user)
    |> then(& &1.library.items)
  end

  describe "Eyra study" do
    # Migration 20220721135702 seeds the organisation `["eyra"]`; a database without it
    # (emptied by another suite) gets one
    setup do
      eyra =
        Systems.Org.Public.get_node(["eyra"]) ||
          Factories.insert!(:org_node, %{identifier: ["eyra"]})

      %{eyra: eyra}
    end

    test "a member of the Eyra organisation can create it", %{eyra: eyra} do
      member = creator()
      :ok = Org.Public.add_member(eyra, member)

      assert_created(:eyra_study, member)
    end

    test "a researcher outside it can't, also with an @eyra.co address" do
      assert_refused(:eyra_study, creator())
      assert_refused(:eyra_study, confirmed("outsider@eyra.co"))
    end

    test "an owner of the Eyra organisation who isn't a member can't", %{eyra: eyra} do
      owner = creator()
      Mica.Authorization.assign_role(owner, eyra, :owner)

      assert_refused(:eyra_study, owner)
    end

    test "the eyra profile doesn't let a researcher in" do
      user = creator()
      {:ok, user} = user |> Ecto.Changeset.change(profiles: ["eyra"]) |> Repo.update()

      assert_refused(:eyra_study, user)
    end

    test "its library offers Questionnaire (test), at the Alliance with key eyra-reference, never its name",
         %{eyra: eyra} do
      test_host = insert_alliance(eyra, "Reference survey host", %{key: "eyra-reference"})
      member = creator()
      :ok = Org.Public.add_member(eyra, member)

      alliance_id = test_host.id

      assert [
               %LibraryItemModel{id: :manual},
               %LibraryItemModel{id: :questionnaire},
               %LibraryItemModel{
                 title: "Questionnaire (test)",
                 description: "A test questionnaire for Eyra: try out the full participant flow.",
                 tool_attrs: %{alliance_id: ^alliance_id}
               }
             ] = library(:eyra_study, member)
    end
  end

  describe "settings" do
    for template <- [:centerdata_study, :eyra_study] do
      test "#{template} has no Contributions tab and recruits through no pool" do
        template = Assignment.Private.get_template(unquote(template))

        assert Assignment.Template.tabs(template)[:contributions] == nil
        assert %Assignment.RuntimeConfig{pool: nil} = Assignment.Template.runtime_config(template)
      end
    end
  end

  test "every template in Next names only Audience selectors Next offers" do
    ids = Assignment.Templates.values() ++ Enum.map(Assignment.TemplateExtension.all(), & &1.id())

    for id <- ids do
      audience = id |> Assignment.Private.get_template() |> Assignment.Template.audience()
      assert Frameworks.Audience.unknown_selectors(audience) == [], inspect(id)
    end
  end
end
