defmodule Next.Systems.Assignment.PanelImportViewTest do
  @moduledoc """
  "Import participants" on the Participants tab of an assignment whose questionnaire goes to
  a panel's survey host (`Systems.Assignment.PanelImportView`): pick the CSV, see the
  preview, confirm, see the result; a rejected file lists its errors and changes nothing.
  Only the study templates offer it.
  """
  # The Eyra organisation's identifier is unique, and the migrations seed it
  use NextWeb.ConnCase, async: false
  use Mica.FeatureFlags.Test
  import Phoenix.LiveViewTest

  alias Mica.Factories
  alias Mica.Repo
  alias Systems.Account.Auth.Centerdata
  alias Systems.Alliance
  alias Systems.Assignment
  alias Systems.Crew
  alias Systems.Org
  alias Systems.Pool
  alias Systems.Project

  @import "[data-testid='panel-import']"

  setup :login_as_creator

  setup %{user: researcher} do
    # In the Audience of every template: the Panl list, Centerdata's sign-in, the Eyra
    # organisation
    pool_manager = Factories.insert!(:admin)
    :ok = Pool.Public.add_researcher(Pool.Assembly.get_or_create_panl(), researcher, pool_manager)
    Repo.insert!(%Centerdata.UserModel{user: researcher, sub: "researcher-#{researcher.id}"})

    eyra =
      Org.Public.get_node(["eyra"]) || Factories.insert!(:org_node, %{identifier: ["eyra"]})

    :ok = Org.Public.add_member(eyra, researcher)

    {:ok, %{project: project}} = Project.Assembly.create("Project", researcher, :empty)
    org = Factories.insert!(:org_node, %{identifier: ["panel", "#{unique()}"]})
    assignment = panel_assignment(:centerdata_study, project, researcher, org)

    %{assignment: assignment, org: org, project: project}
  end

  defp unique, do: System.unique_integer([:positive])

  # An assignment from `template` whose questionnaire goes to the panel of `org`
  defp panel_assignment(template, project, researcher, org) do
    {:ok, %{project_item: %{assignment_id: assignment_id}}} =
      Project.Assembly.create_item(template, "Study", project.root, researcher)

    assignment = Assignment.Public.get!(assignment_id, [:crew, :workflow])
    add_panel_questionnaire(assignment, org)
    assignment
  end

  # A questionnaire task at an Alliance with Centerdata's sign-in
  defp add_panel_questionnaire(%{workflow: workflow}, org) do
    alliance =
      %Alliance.Model{org: org}
      |> Alliance.Model.changeset(%{
        name: "Quest",
        identity_provider: "centerdata",
        launch_url: "https://quest.example.org/launch",
        audience: "https://quest-#{unique()}.example.org",
        issuer: "https://quest-#{unique()}.example.org",
        result_jwks_url: "https://quest.example.org/.well-known/jwks.json"
      })
      |> Repo.insert!()

    tool =
      Factories.insert!(:auth_node)
      |> Assignment.Factories.create_tool()
      |> Ecto.Changeset.change(alliance_id: alliance.id, questionnaire_id: "q1")
      |> Repo.update!()

    Assignment.Factories.create_workflow_item(
      workflow,
      Assignment.Factories.create_tool_ref(tool)
    )
  end

  defp open(conn, assignment) do
    {:ok, view, _html} =
      conn
      |> put_connect_params(%{"viewport" => %{"width" => 1280, "height" => 800}})
      |> live(~m"/assignment/#{assignment.id}/content")

    view
  end

  defp upload(view, csv) do
    input =
      file_input(view, "#{@import} form", :csv, [
        %{name: "members.csv", content: csv, type: "text/csv"}
      ])

    render_upload(input, "members.csv")
  end

  describe "a member of the panel's organisation" do
    setup %{org: org, user: researcher} do
      :ok = Org.Public.add_member(org, researcher)
      :ok
    end

    test "previews, confirms and sees what the import did", %{conn: conn, assignment: assignment} do
      view = open(conn, assignment)

      html = upload(view, "sub,label,email\n111,batch A,jan@example.nl\n222,,\n")
      assert html =~ "Importing members.csv will result in"
      assert html =~ "2 new participants"
      assert Centerdata.get_user_by_sub("111") == nil

      html = view |> element("#{@import} [phx-click='confirm']") |> render_click()

      assert html =~ "The import is done"
      assert html =~ "2 new participants"
      user = Centerdata.get_user_by_sub("111")
      assert %Crew.MemberModel{expired: false} = Crew.Public.get_member(assignment.crew, user)
    end

    test "sees every error of a rejected file, and can't confirm it", %{
      conn: conn,
      assignment: assignment
    } do
      view = open(conn, assignment)

      html = upload(view, "label,label,email\nbatch A,batch B,jan@example.nl\n")

      assert html =~ "members.csv was not imported"
      assert html =~ "The header has no sub column."
      assert html =~ "Column &quot;label&quot; appears more than once."
      refute has_element?(view, "#{@import} [phx-click='confirm']")
    end

    test "sees who was kept for taking part and who had ended, before and after confirming", %{
      conn: conn,
      assignment: assignment
    } do
      view = open(conn, assignment)
      upload(view, "sub\n111\n222\n")
      view |> element("#{@import} [phx-click='confirm']") |> render_click()

      Assignment.Public.expire_member(assignment, Centerdata.get_user_by_sub("111"))
      member = Crew.Public.get_member(assignment.crew, Centerdata.get_user_by_sub("222"))
      Crew.Factories.create_task(assignment.crew, Repo.preload(member, :user), ["opened"])

      html = upload(view, "sub\n111\n")
      assert html =~ "1 listed participant left as is: their participation ended another way"

      assert html =~
               "1 participant kept because they already took part (opened their task or gave consent)"

      html = view |> element("#{@import} [phx-click='confirm']") |> render_click()
      assert html =~ "The import is done"
      assert html =~ "1 listed participant left as is: their participation ended another way"
    end

    test "is told a file is too large, and can pick another one", %{
      conn: conn,
      assignment: assignment
    } do
      view = open(conn, assignment)

      big = "sub\n" <> String.duplicate("1234567890\n", 200_000)

      input =
        file_input(view, "#{@import} form", :csv, [
          %{name: "big.csv", content: big, type: "text/csv"}
        ])

      assert {:error, _} = render_upload(input, "big.csv")
      # The browser sends the form's change event for the chosen file
      view |> element("#{@import} form") |> render_change(%{})

      html = render(view)
      assert html =~ "The file is larger than 2 MB."
      assert has_element?(view, "#{@import} label", "Select file")

      assert upload(view, "sub\n111\n") =~ "Importing members.csv will result in"
    end

    test "is refused on the server once removed from the organisation, before and after the preview",
         %{conn: conn, assignment: assignment, org: org, user: researcher} do
      view = open(conn, assignment)
      upload(view, "sub\n111\n")
      assert has_element?(view, "#{@import} [phx-click='confirm']")

      Org.Public.remove_member(org, researcher)

      html = view |> element("#{@import} [phx-click='confirm']") |> render_click()
      assert html =~ "You can&#39;t import participants here."

      html = upload(view, "sub\n222\n")
      assert html =~ "You can&#39;t import participants here."
      refute has_element?(view, "#{@import} [phx-click='confirm']")

      assert Centerdata.get_user_by_sub("111") == nil
      assert Centerdata.get_user_by_sub("222") == nil
    end

    test "sees it in both study templates", %{
      conn: conn,
      project: project,
      org: org,
      user: researcher
    } do
      for template <- [:centerdata_study, :eyra_study] do
        assignment = panel_assignment(template, project, researcher, org)

        assert has_element?(open(conn, assignment), @import), inspect(template)
      end
    end

    # The view's every step checks `may_import?/3` on the server (`authorized?/1`); here
    # the view never mounts, so the test asks it directly
    test "doesn't see it in the Questionnaire, Data donation and Probe templates, and the server refuses an import there",
         %{conn: conn, project: project, org: org, user: researcher} do
      set_feature_flag(:probe, true)

      for template <- [:questionnaire, :data_donation, :probe] do
        assignment = panel_assignment(template, project, researcher, org)
        assert {:ok, panel} = Assignment.PanelImport.panel(assignment), inspect(template)

        refute has_element?(open(conn, assignment), @import), inspect(template)

        refute Assignment.PanelImport.may_import?(researcher, assignment, panel),
               inspect(template)
      end
    end
  end

  test "an owner outside the panel's organisation can't import", %{
    conn: conn,
    assignment: assignment
  } do
    view = open(conn, assignment)

    refute has_element?(view, @import)
  end
end
