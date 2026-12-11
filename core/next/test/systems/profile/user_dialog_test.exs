defmodule Next.Systems.Profile.UserDialogTest do
  @moduledoc "Next's profiles in a user's dialog on Admin → Users (`Systems.Admin.UserModalView`)."
  use NextWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Mica.Factories
  alias Systems.Account
  alias Systems.Admin

  defp open(conn, user) do
    {:ok, view, _html} =
      conn
      |> Map.put(:request_path, "/admin/config")
      |> live_isolated(Admin.UserModalView, session: %{"user_id" => user.id})

    render_click(view, "select_tab", %{"tab" => "profiles"})
    view
  end

  defp profiles(user), do: Account.Public.get_user!(user.id).profiles

  test "a system admin switches the user's LISS and Eyra profiles", %{conn: conn} do
    {:ok, conn: conn, user: _admin} = login_as_admin(%{conn: conn})
    member = Factories.insert!(:member)
    Account.Public.add_profile(member, "liss")
    view = open(conn, member)

    assert has_element?(view, "[data-testid='profile-liss-checkbox'][checked]")
    refute has_element?(view, "[data-testid='profile-eyra-checkbox'][checked]")

    view |> element("[data-testid='profile-eyra-checkbox']") |> render_click()
    view |> element("[data-testid='profile-liss-checkbox']") |> render_click()
    render_click(view, "toggle_profile", %{"profile" => "admin"})

    assert profiles(member) == ["eyra"]
    assert has_element?(view, "[data-testid='profile-eyra-checkbox'][checked]")
  end

  test "a crafted toggle from someone else changes nothing", %{conn: conn} do
    {:ok, conn: conn, user: _creator} = login(Factories.insert!(:creator), %{conn: conn})
    member = Factories.insert!(:member)

    render_click(open(conn, member), "toggle_profile", %{"profile" => "eyra"})

    assert profiles(member) == []
  end
end
