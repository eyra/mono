defmodule MicaSaas.Systems.Alliance.CallbackPageTest do
  use MicaSaasWeb.ConnCase, async: false
  use Gettext, backend: MicaWeb.Gettext
  import Phoenix.LiveViewTest

  alias Mica.Repo
  alias Systems.Alliance
  alias Systems.Assignment
  alias Systems.Crew
  alias Systems.Monitor

  @title "Diary questionnaire week 3"

  setup :login_as_member

  setup do
    workflow = Factories.insert!(:workflow, %{})
    tool = Factories.insert!(:alliance_tool, %{director: :assignment})

    item =
      Factories.insert!(:workflow_item, %{
        workflow: workflow,
        tool_ref: Factories.insert!(:tool_ref, %{alliance_tool: tool}),
        title: @title,
        position: 0
      })

    crew = Factories.insert!(:crew)
    Factories.insert!(:assignment, %{workflow: workflow, crew: crew})

    %{tool: tool, crew: crew, item: item}
  end

  test "a participant returning from the questionnaire gets their task completed", %{
    conn: conn,
    user: user,
    tool: tool,
    crew: crew,
    item: item
  } do
    member = Factories.insert!(:crew_member, %{crew: crew, user: user})

    {:ok, task} =
      Crew.Public.create_task(crew, [user], ["item=#{item.id}", "member=#{member.id}"])

    {:ok, _view, html} = live(conn, "/alliance/#{tool.id}/callback")

    assert html =~ @title
    assert html =~ dgettext("eyra-crew", "task.completed.title")
    assert %{status: :completed} = Crew.Public.get_task!(task.id)
  end

  test "a participant of a task at an Alliance goes to the assignment and the task stays open",
       %{conn: conn, user: user, tool: tool, crew: crew, item: item} do
    %{id: assignment_id} = Assignment.Public.get_by_tool(tool)
    org = Factories.insert!(:org_node, %{identifier: ["alliance", "callback"]})

    alliance =
      %Alliance.Model{org: org}
      |> Alliance.Model.changeset(%{
        name: "Quest",
        identity_provider: "centerdata",
        launch_url: "https://quest.example.org/launch",
        audience: "https://quest.example.org",
        issuer: "https://quest.example.org",
        result_jwks_url: "https://quest.example.org/.well-known/jwks.json"
      })
      |> Repo.insert!()

    tool = tool |> Ecto.Changeset.change(alliance_id: alliance.id) |> Repo.update!()
    member = Factories.insert!(:crew_member, %{crew: crew, user: user})

    {:ok, task} =
      Crew.Public.create_task(crew, [user], ["item=#{item.id}", "member=#{member.id}"])

    assert {:error, {:live_redirect, %{to: to}}} = live(conn, "/alliance/#{tool.id}/callback")
    assert to == "/assignment/#{assignment_id}"
    assert %{status: :pending} = Crew.Public.get_task!(task.id)
    assert Repo.all(Alliance.ResultModel) == []
  end

  test "a participant who opens the page twice finishes the task once", %{
    conn: conn,
    user: user,
    tool: tool,
    crew: crew,
    item: item
  } do
    member = Factories.insert!(:crew_member, %{crew: crew, user: user})
    Crew.Public.create_task(crew, [user], ["item=#{item.id}", "member=#{member.id}"])

    {:ok, _view, _html} = live(conn, "/alliance/#{tool.id}/callback")
    {:ok, _view, _html} = live(conn, "/alliance/#{tool.id}/callback")

    assert Monitor.Public.event({item, :finished, user}) |> Monitor.Public.count() == 1
  end

  test "a tester sees the tester view with the task's title", %{
    conn: conn,
    user: user,
    tool: tool
  } do
    Assignment.Public.assign_tester_role(tool, user)

    {:ok, _view, html} = live(conn, "/alliance/#{tool.id}/callback")

    assert html =~ @title
    assert html =~ dgettext("eyra-crew", "tester.completed.subtitle")
  end

  test "a user who is no participant sees that the task has expired, without its title", %{
    conn: conn,
    tool: tool
  } do
    {:ok, _view, html} = live(conn, "/alliance/#{tool.id}/callback")

    assert html =~ dgettext("eyra-crew", "task.expired.subtitle")
    refute html =~ @title
  end

  test "an expired participant sees that the task has expired and the task stays open", %{
    conn: conn,
    user: user,
    tool: tool,
    crew: crew,
    item: item
  } do
    member = Factories.insert!(:crew_member, %{crew: crew, user: user, expired: true})

    {:ok, task} =
      Crew.Public.create_task(crew, [user], ["item=#{item.id}", "member=#{member.id}"])

    {:ok, _view, html} = live(conn, "/alliance/#{tool.id}/callback")

    assert html =~ dgettext("eyra-crew", "task.expired.subtitle")
    refute html =~ @title
    assert %{status: :pending} = Crew.Public.get_task!(task.id)
  end
end
