defmodule MicaSaas.Systems.NextAction.OpenTest do
  @moduledoc """
  Clicking a To-do's button clears that To-do, then goes where the button leads
  (Flux 10598094530). Uses the "You can now create <pool> studies" To-do
  (`Pool.NextActions.CreateStudies`), which nothing else cleared on a click.
  """
  use MicaSaasWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  alias Mica.Factories
  alias Systems.NextAction
  alias Systems.Pool

  setup [:login_as_creator]

  setup %{user: user} do
    owner = Factories.insert!(:creator)
    citizens = pool(owner, "Citizens", :citizen)
    students = pool(owner, "Students", :student)

    :ok = Pool.Public.add_researcher(students, user, owner)
    :ok = Pool.Public.add_researcher(citizens, user, owner)

    %{owner: owner, citizens: citizens}
  end

  defp pool(owner, name, director) do
    pool = Factories.insert!(:pool, %{name: name, director: director})
    Mica.Authorization.assign_role(owner, pool.org, :owner)
    pool
  end

  # The Desktop and the href of its To-do's button, which must POST.
  defp desktop_button(conn) do
    {:ok, view, _html} = live(conn, ~m"/desktop")

    href =
      href(view, "[data-testid='next-action-highlight'] a[data-method='post']", "Citizens")

    {view, href}
  end

  defp href(view, selector, text) do
    [href] =
      view
      |> element(selector, "You can now create #{text} studies")
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.query("a")
      |> LazyHTML.attribute("href")

    href
  end

  defp titles(user), do: Enum.map(NextAction.Public.list_next_actions(user), & &1.title)

  test "clicking the Desktop's To-do clears that To-do and goes to the projects",
       %{conn: conn, user: user} do
    {view, button} = desktop_button(conn)

    assert redirected_to(post(conn, button)) == "/project"

    assert titles(user) == ["You can now create Students studies"]
    refute render(view) =~ "You can now create Citizens studies"
  end

  test "clicking a To-do's button on the To-do page clears only that To-do",
       %{conn: conn, user: user} do
    {:ok, view, _html} = live(conn, ~m"/todo")
    href = href(view, "#next-actions a[data-method='post']", "Students")

    assert redirected_to(post(conn, href)) == "/project"
    assert titles(user) == ["You can now create Citizens studies"]
  end

  test "opening the button in a new tab goes to the projects and keeps the To-do",
       %{conn: conn, user: user} do
    {_view, button} = desktop_button(conn)

    assert redirected_to(get(conn, button)) == "/project"

    assert Enum.sort(titles(user)) == [
             "You can now create Citizens studies",
             "You can now create Students studies"
           ]
  end

  test "a second click, once the To-do is gone, still goes to the projects", %{conn: conn} do
    {_view, button} = desktop_button(conn)
    post(conn, button)

    assert redirected_to(post(conn, button)) == "/project"
  end

  test "a To-do that is gone leads only to a path on this site", %{conn: conn} do
    for to <- ["https://evil.example", "//evil.example"] do
      query = URI.encode_query(action: "Elixir.Systems.Pool.NextActions.CreateStudies", to: to)
      assert redirected_to(post(conn, "/todo/open?" <> query)) == "/todo"
    end
  end

  test "another user's click clears nothing of this user", %{user: user, conn: conn} do
    {_view, button} = desktop_button(conn)
    other_user = Factories.insert!(:creator)
    {:ok, other} = login(other_user, %{conn: MicaSaasWeb.ConnCase.build_conn()})

    post(other[:conn], button)
    assert length(titles(user)) == 2
  end

  test "a POST without a valid CSRF token is refused and clears nothing",
       %{conn: conn, user: user} do
    {_view, button} = desktop_button(conn)
    conn = Plug.Conn.put_private(conn, :plug_skip_csrf_protection, false)

    assert_raise Plug.CSRFProtection.InvalidCSRFTokenError, fn ->
      post(conn, button, %{"_csrf_token" => "forged"})
    end

    assert length(titles(user)) == 2
  end
end
