defmodule MicaSaas.Systems.Assignment.PanelInfoPerAssignmentTest do
  @moduledoc """
  The panel info a panel link gives the session (the end-of-workflow URL and the participant
  id from the link) belongs to the assignment the link entered, not to the whole session.
  """
  use MicaSaasWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  alias Systems.Account
  alias Systems.Affiliate
  alias Systems.Assignment
  alias Systems.Crew
  alias Systems.Workflow

  @done_button "[phx-click='done']"
  @redirect_url "https://panel.example.org/done"
  @participant "participant-a"

  setup %{conn: conn} do
    assignment_a =
      data_donation(Assignment.Factories.create_assignment_with_affiliate(@redirect_url))

    assignment_b = data_donation(Assignment.Factories.create_assignment_with_multiple_tasks())

    sqid = Affiliate.Sqids.encode!([0, assignment_a.id])
    conn = get(conn, "/a/#{sqid}?p=#{@participant}")
    assert redirected_to(conn) == "/assignment/#{assignment_a.id}?via=affiliate"

    %{user: user} = Affiliate.Public.obtain_user!(@participant, assignment_a.affiliate)
    Assignment.Public.add_participant!(assignment_b, user)

    for %{id: id} <- [assignment_a, assignment_b] do
      Account.Public.mark_as_visited(user, {:assignment_information, id})
    end

    %{conn: conn, user: user, assignment_a: assignment_a, assignment_b: assignment_b}
  end

  test "another assignment opened in the same session doesn't get the panel link's info", %{
    conn: conn,
    user: user,
    assignment_b: assignment_b
  } do
    page = open(conn, assignment_b)

    refute has_element?(page, @done_button)

    open_first_task(page, assignment_b)
    assert task_links(page) == [task_url(public_id(assignment_b, user))]

    finish(page, assignment_b)
    assert eventually_has_element?(page, "[data-testid='finished-view']")
    refute render(page) =~ "panel.example.org"
  end

  test "the assignment the panel link entered keeps its info when another is entered", %{
    conn: conn,
    assignment_a: assignment_a,
    assignment_b: assignment_b
  } do
    conn = get(conn, "/assignment/#{assignment_b.id}/apply")
    assert redirected_to(conn) == "/assignment/#{assignment_b.id}"
    page = open(conn, assignment_a)

    assert has_element?(page, @done_button)

    open_first_task(page, assignment_a)
    assert task_links(page) == [task_url(@participant)]

    finish(page, assignment_a)
    assert eventually_has_element?(page, "[data-testid='finished-view']")
    assert has_element?(page, "a[href^='#{@redirect_url}']")
  end

  # A list with more than one task, whose done button needs an end-of-workflow URL
  defp data_donation(assignment) do
    assignment
    |> Ecto.Changeset.change(special: :data_donation)
    |> Mica.Repo.update!()
    |> Assignment.Factories.add_task()
    |> Mica.Repo.preload(Assignment.Model.preload_graph(:down), force: true)
  end

  defp open(conn, %{id: id}) do
    {:ok, page, _html} = live(conn, ~m"/assignment/#{id}")
    page
  end

  defp open_first_task(page, assignment) do
    task_list = find_child(page, Assignment.CrewTaskListView)
    [item | _] = items(assignment)
    send_event(task_list, :work_item_selected, %{"item" => "#{item.id}"})
  end

  # The participant id a task gets shows in the link to its questionnaire
  defp task_links(page) do
    page
    |> render()
    |> Floki.parse_document!()
    |> Floki.attribute("a[href^='https://example.org/alliance/']", "href")
  end

  defp task_url(participant), do: "https://example.org/alliance/123?participant=#{participant}"

  defp finish(page, assignment) do
    task_list = find_child(page, Assignment.CrewTaskListView)

    for %{id: id} <- items(assignment) do
      send_event(task_list, :work_item_selected, %{"item" => "#{id}"})
      send_event(task_list, :tool_completed)
    end

    render(page)
  end

  defp items(%Assignment.Model{workflow: workflow}), do: Workflow.Model.ordered_items(workflow)
  defp public_id(%{crew: crew}, user), do: Crew.Public.member(crew, user).public_id

  defp send_event(view, name, payload \\ %{}) do
    send(view.pid, {:live_nest_event, %LiveNest.Event{name: name, payload: payload}})
    render(view)
  end

  defp find_child(view, module) do
    Enum.find_value(live_children(view), fn child ->
      if child.module == module, do: child, else: find_child(child, module)
    end)
  end
end
