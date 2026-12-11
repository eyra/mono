defmodule Next.Systems.Profile.AdminViewTest do
  use NextWeb.ConnCase, async: true
  use NextWeb, :verified_routes

  import Phoenix.LiveViewTest

  alias Mica.Factories
  alias Next.Systems.Profile
  alias Systems.Account

  defp mount_view(conn, user) do
    {:ok, view, _html} =
      conn
      |> Map.put(:request_path, "/admin/config")
      |> live_isolated(Profile.AdminView, session: %{"user" => user})

    view
  end

  defp find(view, email) do
    view |> element("[data-testid='profile-find-form']") |> render_submit(%{"email" => email})
  end

  defp profiles(user), do: Account.Public.get_user!(user.id).profiles

  test "the Admin page shows the Profiles tab to a system admin", %{conn: conn} do
    {:ok, conn: conn, user: _admin} = login_as_admin(%{conn: conn})
    {:ok, view, _html} = live(conn, ~p"/admin/config")

    assert find_live_child(view, "admin_profiles_view")
  end

  test "a system admin finds an account by its email address and switches its profiles",
       %{conn: conn} do
    member = Factories.insert!(:member, %{email: "member@example.com"})
    Account.Public.add_profile(member, "liss")
    view = mount_view(conn, Factories.insert!(:admin))

    find(view, " member@example.com ")
    assert has_element?(view, "[data-testid='profile-liss-checkbox'][checked]")
    refute has_element?(view, "[data-testid='profile-eyra-checkbox'][checked]")

    view |> element("[data-testid='profile-eyra-checkbox']") |> render_click()
    view |> element("[data-testid='profile-liss-checkbox']") |> render_click()

    assert profiles(member) == ["eyra"]
    assert has_element?(view, "[data-testid='profile-eyra-checkbox'][checked]")
  end

  test "an email address without an account says so", %{conn: conn} do
    view = mount_view(conn, Factories.insert!(:admin))

    find(view, "nobody@example.com")

    assert has_element?(view, "[data-testid='profile-not-found']")
  end

  test "anyone else sees nothing, and a crafted find or toggle changes nothing", %{conn: conn} do
    member = Factories.insert!(:member, %{email: "member@example.com"})
    view = mount_view(conn, Factories.insert!(:creator))

    refute has_element?(view, "[data-testid='profile-find-form']")
    render_hook(view, "find", %{"email" => "member@example.com"})
    render_hook(view, "toggle", %{"profile" => "eyra"})

    assert profiles(member) == []
  end
end
