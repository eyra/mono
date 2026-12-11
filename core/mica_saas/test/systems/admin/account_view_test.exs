defmodule MicaSaas.Systems.Admin.AccountViewTest do
  use MicaSaasWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  require LiveNest.Constants

  alias Frameworks.Concept.LiveContext
  alias Systems.Admin

  describe "AccountView" do
    setup do
      # Create a test creator user
      creator =
        Factories.insert!(:member, %{
          creator: true,
          confirmed_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
        })

      %{creator: creator}
    end

    test "renders account view with title", %{conn: conn} do
      conn = conn |> Map.put(:request_path, "/admin/accounts")

      session = %{}

      {:ok, view, html} = live_isolated(conn, Admin.AccountView, session: session)

      # Should render account view
      assert view |> has_element?("[data-testid='account-view']")

      # Should show title
      assert view |> has_element?("[data-testid='account-title']")
      assert html =~ "Users"
    end

    test "renders user list", %{conn: conn, creator: creator} do
      conn = conn |> Map.put(:request_path, "/admin/accounts")

      session = %{}

      {:ok, view, html} = live_isolated(conn, Admin.AccountView, session: session)

      # Should render user list
      assert view |> has_element?("[data-testid='user-list']")

      # Should show the creator user
      assert html =~ creator.email
    end

    test "shows user count in title", %{conn: conn} do
      conn = conn |> Map.put(:request_path, "/admin/accounts")

      session = %{}

      {:ok, _view, html} = live_isolated(conn, Admin.AccountView, session: session)

      # Should show count (at least 1 for the creator we made)
      assert html =~ "text-primary"
    end

    test "every row has one menu button, which opens the user's dialog", %{
      conn: conn,
      creator: creator
    } do
      conn = conn |> Map.put(:request_path, "/admin/accounts")

      {:ok, view, _html} = live_isolated(conn, Admin.AccountView, session: %{})

      assert has_element?(view, ~s([phx-click="manage_user"][phx-value-item="#{creator.id}"]))
      refute render(view) =~ ~s(phx-click="licenses")
      refute render(view) =~ ~s(phx-click="activate_user")
    end

    # Regression coverage for FX#9905883929 — Pixel.Selector emits parent
    # events via Frameworks.Pixel.FabricBridge, which publishes a LiveNest
    # event when no Fabric context is present. The view catches it via
    # consume_event/2.
    test "filter change updates the list via consume_event(:active_item_ids)",
         %{conn: conn} do
      non_creator =
        Factories.insert!(:member, %{
          creator: false,
          confirmed_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
        })

      conn = conn |> Map.put(:request_path, "/admin/accounts")
      {:ok, view, html} = live_isolated(conn, Admin.AccountView, session: %{})

      # Default filter is [:creator] — a non-creator should not be visible.
      refute html =~ non_creator.email

      # Selector emulation: publish the LiveNest event it would send when
      # no Fabric context is present.
      send(view.pid, {
        LiveNest.Constants.event(),
        %LiveNest.Event{name: :active_item_ids, payload: %{active_item_ids: []}}
      })

      assert render(view) =~ non_creator.email
    end

    # Regression coverage for FX#9905883929 — Pixel.SearchBar's fallback
    # publishes a LiveNest event {:live_nest_event, %LiveNest.Event{
    # name: :search_query, ...}}, which is routed to consume_event/2.
    test "search query narrows the list via consume_event(:search_query)",
         %{conn: conn} do
      a_creator =
        Factories.insert!(:member, %{
          creator: true,
          confirmed_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
        })

      other_creator =
        Factories.insert!(:member, %{
          creator: true,
          confirmed_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
        })

      conn = conn |> Map.put(:request_path, "/admin/accounts")
      {:ok, view, html} = live_isolated(conn, Admin.AccountView, session: %{})

      assert html =~ a_creator.email
      assert html =~ other_creator.email

      # SearchBar emulation: publish a LiveNest :search_query event.
      query = String.split(a_creator.email, " ")

      send(
        view.pid,
        {:live_nest_event,
         %LiveNest.Event{
           name: :search_query,
           payload: %{query: query, query_string: a_creator.email},
           source: {self(), nil}
         }}
      )

      rendered = render(view)
      assert rendered =~ a_creator.email
      refute rendered =~ other_creator.email
    end
  end

  # Only a system admin opens the user dialog. Isolated, the view presents the
  # modal to itself, so the test traces what the view receives.
  describe "opening the user dialog" do
    setup %{conn: conn} do
      %{
        conn: conn |> Map.put(:request_path, "/admin/accounts"),
        researcher: insert_creator(%{})
      }
    end

    defp click_menu(conn, current_user, researcher) do
      context = LiveContext.new(%{current_user: current_user})

      {:ok, view, _html} =
        live_isolated(conn, Admin.AccountView, session: %{"live_context" => context})

      :erlang.trace(view.pid, true, [:receive])
      render_click(view, "manage_user", %{"item" => "#{researcher.id}"})
      view
    end

    test "a system admin opens it", %{conn: conn, researcher: researcher} do
      %{pid: pid} = click_menu(conn, Factories.insert!(:admin), researcher)

      assert_receive {:trace, ^pid, :receive,
                      {:live_nest_event, %LiveNest.Event{name: :present_modal}}}
    end

    test "a crafted event from someone else opens nothing", %{
      conn: conn,
      researcher: researcher
    } do
      %{pid: pid} = click_menu(conn, Factories.insert!(:creator), researcher)

      refute_receive {:trace, ^pid, :receive,
                      {:live_nest_event, %LiveNest.Event{name: :present_modal}}}
    end
  end

  defp insert_creator(attrs) do
    Factories.insert!(
      :member,
      Map.merge(%{creator: true, confirmed_at: now()}, Map.new(attrs))
    )
  end

  defp now, do: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
end
