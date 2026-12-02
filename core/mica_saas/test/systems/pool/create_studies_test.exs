defmodule MicaSaas.Systems.Pool.CreateStudiesTest do
  @moduledoc """
  UC-LINK-04: a researcher the pool manager puts on a pool's researcher list
  gets the "You can now create <pool> studies" To-do, which opens their
  projects. Removing them clears it.
  """
  use MicaSaasWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  alias Mica.Factories
  alias Systems.NextAction
  alias Systems.Pool

  setup [:login_as_creator]

  setup do
    pool = Factories.insert!(:pool, %{name: "Citizens", director: :citizen})
    owner = Factories.insert!(:creator)
    Mica.Authorization.assign_role(owner, pool.org, :owner)

    %{pool: pool, owner: owner}
  end

  test "the To-do names the pool and opens the researcher's projects", %{
    pool: pool,
    owner: owner,
    user: user
  } do
    :ok = Pool.Public.add_researcher(pool, user, owner)

    assert [
             %{
               title: "You can now create Citizens studies",
               description: "You've been added to the Citizens researcher list.",
               cta_label: "Go to projects",
               cta_action: %{type: :redirect, to: "/project"}
             }
           ] = NextAction.Public.list_next_actions(user)
  end

  test "the To-do page shows it until the researcher is removed", %{
    conn: conn,
    pool: pool,
    owner: owner,
    user: user
  } do
    :ok = Pool.Public.add_researcher(pool, user, owner)

    {:ok, view, html} = live(conn, ~m"/todo")
    assert html =~ "You can now create Citizens studies"

    :ok = Pool.Public.remove_researcher(pool, user, owner)

    refute render(view) =~ "You can now create Citizens studies"
    assert [] = NextAction.Public.list_next_actions(user)
  end
end
