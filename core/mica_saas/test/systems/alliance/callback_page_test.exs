defmodule MicaSaas.Systems.Alliance.CallbackPageTest do
  use MicaSaasWeb.ConnCase, async: false
  use Gettext, backend: MicaWeb.Gettext
  import Phoenix.LiveViewTest

  alias Systems.Crew

  setup :login_as_member

  setup do
    workflow = Factories.insert!(:workflow, %{})
    tool = Factories.insert!(:alliance_tool, %{director: :assignment})

    item =
      Factories.insert!(:workflow_item, %{
        workflow: workflow,
        tool_ref: Factories.insert!(:tool_ref, %{alliance_tool: tool}),
        title: "Survey",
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

    assert html =~ "Survey"
    assert html =~ dgettext("eyra-crew", "task.completed.title")
    assert %{status: :completed} = Crew.Public.get_task!(task.id)
  end

  test "a user who is no participant sees that the task has expired", %{
    conn: conn,
    tool: tool
  } do
    {:ok, _view, html} = live(conn, "/alliance/#{tool.id}/callback")

    assert html =~ "Survey"
    assert html =~ dgettext("eyra-crew", "task.expired.subtitle")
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

    assert html =~ "Survey"
    assert html =~ dgettext("eyra-crew", "task.expired.subtitle")
    assert %{status: :pending} = Crew.Public.get_task!(task.id)
  end
end
