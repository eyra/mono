defmodule MicaSaas.Systems.Account.ProfileViewTest do
  use MicaSaasWeb.ConnCase, async: false
  import Phoenix.LiveViewTest
  import Frameworks.Signal.TestHelper

  alias Mica.Repo
  alias Frameworks.Concept.LiveContext
  alias Systems.Account

  setup do
    isolate_signals()

    user = Factories.insert!(:member)

    %{user: user}
  end

  describe "rendering" do
    test "renders profile view with title and form", %{conn: conn, user: user} do
      conn = conn |> Map.put(:request_path, "/user/account")

      live_context =
        LiveContext.new(%{
          user_id: user.id,
          show_signout_button: true,
          show_email: true,
          show_top_margin: false,
          show_title: true
        })

      session = %{"live_context" => live_context}

      {:ok, view, html} = live_isolated(conn, Account.ProfileView, session: session)

      # Should render title
      assert html =~ "Profile"

      # Should render form elements
      assert view |> has_element?("[data-testid='profile-view']")

      # Should render name inputs
      assert html =~ "fullname"
      assert html =~ "displayname"

      # Should render email (non-editable)
      assert html =~ user.email
    end

    test "renders signout button", %{conn: conn, user: user} do
      conn = conn |> Map.put(:request_path, "/user/account")

      live_context =
        LiveContext.new(%{
          user_id: user.id,
          show_signout_button: true,
          show_email: true,
          show_top_margin: false,
          show_title: true
        })

      session = %{"live_context" => live_context}

      {:ok, _view, html} = live_isolated(conn, Account.ProfileView, session: session)

      # Should render signout button
      assert html =~ "Sign out" or html =~ "Uitloggen"
    end

    test "shows the standard loading state before submitting sign-out", %{conn: conn, user: user} do
      conn = conn |> Map.put(:request_path, "/user/account")

      live_context =
        LiveContext.new(%{
          user_id: user.id,
          show_signout_button: true,
          show_email: true,
          show_top_margin: false,
          show_title: true
        })

      {:ok, view, _html} =
        live_isolated(conn, Account.ProfileView, session: %{"live_context" => live_context})

      html = render_click(view, "signout")

      assert html =~ "prism-button--loading"
      refute html =~ "spinner_static_delete"
      assert_push_event(view, "auth:signout", %{url: "/user/session"})
    end

    test "delete account asks for confirmation, can be cancelled, then sends the delete", %{
      conn: conn,
      user: user
    } do
      conn = conn |> Map.put(:request_path, "/user/account")

      live_context =
        LiveContext.new(%{
          user_id: user.id,
          show_signout_button: true,
          show_email: true,
          show_top_margin: false,
          show_title: true
        })

      {:ok, view, html} =
        live_isolated(conn, Account.ProfileView, session: %{"live_context" => live_context})

      assert html =~ "Delete account"
      refute html =~ "This can&#39;t be undone"

      assert render_click(view, "delete_account") =~ "This can&#39;t be undone"
      refute render_click(view, "cancel_delete_account") =~ "This can&#39;t be undone"

      render_click(view, "delete_account")
      render_click(view, "confirm_delete_account")
      assert_push_event(view, "auth:signout", %{url: "/user/account"})
    end

    test "an owner is told to hand over their content instead", %{conn: conn, user: user} do
      conn = conn |> Map.put(:request_path, "/user/account")

      Factories.insert!(:project, %{
        name: "Owned",
        auth_node:
          Factories.build(:auth_node, %{
            role_assignments: [Factories.build(:owner, %{user: user})]
          })
      })

      live_context =
        LiveContext.new(%{
          user_id: user.id,
          show_signout_button: true,
          show_email: true,
          show_top_margin: false,
          show_title: true
        })

      {:ok, view, _html} =
        live_isolated(conn, Account.ProfileView, session: %{"live_context" => live_context})

      html = render_click(view, "delete_account")
      assert html =~ "First hand over"
      refute html =~ "confirm_delete_account"
    end
  end

  describe "form interactions" do
    test "saves fullname on change", %{conn: conn, user: user} do
      conn = conn |> Map.put(:request_path, "/user/account")

      live_context =
        LiveContext.new(%{
          user_id: user.id,
          show_signout_button: true,
          show_email: true,
          show_top_margin: false,
          show_title: true
        })

      session = %{"live_context" => live_context}

      {:ok, view, _html} = live_isolated(conn, Account.ProfileView, session: session)

      # Submit name change
      view |> render_change("save", %{"user_profile_edit_model" => %{"fullname" => "New Name"}})

      # Verify it was saved
      profile = Account.Public.get_profile(user) |> Repo.reload!()
      assert profile.fullname == "New Name"
    end

    test "saves displayname on change", %{conn: conn, user: user} do
      conn = conn |> Map.put(:request_path, "/user/account")

      live_context =
        LiveContext.new(%{
          user_id: user.id,
          show_signout_button: true,
          show_email: true,
          show_top_margin: false,
          show_title: true
        })

      session = %{"live_context" => live_context}

      {:ok, view, _html} = live_isolated(conn, Account.ProfileView, session: session)

      # Submit displayname change
      view
      |> render_change("save", %{"user_profile_edit_model" => %{"displayname" => "NewDisplay"}})

      # Verify it was saved - displayname is stored on the user, not the profile
      updated_user = Account.Public.get_user!(user.id)
      assert updated_user.displayname == "NewDisplay"
    end
  end

  describe "creator-specific fields" do
    test "shows title field for creator users", %{conn: conn} do
      creator = Factories.insert!(:member, %{creator: true})

      conn = conn |> Map.put(:request_path, "/user/account")

      live_context =
        LiveContext.new(%{
          user_id: creator.id,
          show_signout_button: true,
          show_email: true,
          show_top_margin: false,
          show_title: true
        })

      session = %{"live_context" => live_context}

      {:ok, _view, html} = live_isolated(conn, Account.ProfileView, session: session)

      # Should render title input for creators
      assert html =~ "title"
    end

    test "hides title field for non-creator users", %{conn: conn, user: user} do
      conn = conn |> Map.put(:request_path, "/user/account")

      live_context =
        LiveContext.new(%{
          user_id: user.id,
          show_signout_button: true,
          show_email: true,
          show_top_margin: false,
          show_title: true
        })

      session = %{"live_context" => live_context}

      {:ok, _view, html} = live_isolated(conn, Account.ProfileView, session: session)

      # Should NOT render title input for non-creators
      # Check that Professional title label is not present
      refute html =~ "Professional title" or html =~ "Professionele titel"
    end
  end
end
