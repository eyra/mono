defmodule MicaSaas.Systems.Pool.ResearchersViewTest do
  @moduledoc """
  UC-LINK-04 part 2: the Researchers tab on the pool admin page, where the pool
  manager invites researchers by their full email address and removes them.
  """
  use MicaSaasWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Frameworks.Concept.LiveContext
  alias Mica.Factories
  alias Systems.Account
  alias Systems.Org
  alias Systems.Pool

  @search_form "#researchers_editor_search_bar_form"

  setup ctx do
    pool = Factories.insert!(:pool, %{name: "Citizens", director: :citizen})

    owner =
      Factories.insert!(:creator, %{
        email: "owner@uni.test",
        displayname: "Olga",
        profile: %Account.UserProfileModel{fullname: "Olga Owner"}
      })

    Mica.Authorization.assign_role(owner, pool.org, :owner)

    researcher =
      Factories.insert!(:creator, %{
        email: "ada@uni.test",
        displayname: "Ada",
        profile: %Account.UserProfileModel{fullname: "Ada Lovelace"}
      })

    {:ok, ctx} = login(owner, ctx)

    {:ok,
     conn: ctx[:conn],
     pool: pool,
     owner: owner,
     researcher: researcher,
     context: LiveContext.new(%{pool_id: pool.id, locale: :en})}
  end

  defp open_tab(conn, %{data: %{pool_id: pool_id}} = context) do
    conn = Map.put(conn, :request_path, "/pool/#{pool_id}/content")

    {:ok, view, _html} =
      live_isolated(conn, Pool.ResearchersView, session: %{"live_context" => context})

    view
  end

  # Each text first appears after the one before it. Strictly after: the
  # heading "Researchers" is also how the explanation starts, so a heading
  # below the explanation finds both at the same place.
  defp assert_in_order(html, texts) do
    positions = Enum.map(texts, fn text -> html |> :binary.match(text) |> elem(0) end)
    assert positions == positions |> Enum.uniq() |> Enum.sort()
  end

  # The search bar updates the editor with send_update; render/1 waits for it.
  defp search(view, query) do
    view
    |> form(@search_form, %{query: query})
    |> render_change()

    render(view)
  end

  defp add_button(%{id: id}), do: "[phx-click='add'][phx-value-item='#{id}']"
  defp remove_button(%{id: id}), do: "[phx-click='remove'][phx-value-item='#{id}']"

  defp click(view, selector) do
    view |> element(selector) |> render_click()
    # The editor tells the view with a message; render/1 waits for it.
    render(view)
  end

  describe "the pool admin page" do
    test "shows the Researchers tab to an owner of the pool's organisation", %{
      conn: conn,
      pool: pool
    } do
      {:ok, _view, html} = live(conn, ~m"/pool/#{pool.id}/content")

      assert html =~ "Researchers"
      assert html =~ "pool-researchers-view"
    end
  end

  describe "inviting" do
    test "a manager invites a researcher by their full email address", %{
      conn: conn,
      context: context,
      pool: pool,
      researcher: researcher
    } do
      view = open_tab(conn, context)

      search(view, researcher.email)
      html = click(view, add_button(researcher))

      assert Pool.Public.researcher?(pool, researcher)
      assert html =~ researcher.email
      assert html =~ "Invited by Olga"
      assert has_element?(view, remove_button(researcher))
    end

    test "a partial address finds nobody and says so", %{
      conn: conn,
      context: context,
      researcher: researcher
    } do
      view = open_tab(conn, context)

      html = search(view, "ada@uni")

      assert html =~ "No one found with this email address."
      refute has_element?(view, add_button(researcher))
    end

    test "an unknown address finds nobody and says so", %{
      conn: conn,
      context: context,
      pool: pool
    } do
      view = open_tab(conn, context)

      html = search(view, "nobody@uni.test")

      assert html =~ "No one found with this email address."
      refute has_element?(view, "[phx-click='add']")
      assert [] = Pool.Public.list_researchers(pool)
    end

    test "a researcher already on the list shows Already added", %{
      conn: conn,
      context: context,
      pool: pool,
      owner: owner,
      researcher: researcher
    } do
      :ok = Pool.Public.add_researcher(pool, researcher, owner)
      view = open_tab(conn, context)

      html = search(view, String.upcase(researcher.email))

      assert html =~ "Already added"
      refute has_element?(view, add_button(researcher))
    end

    test "a participant account gets the researcher-accounts-only message and nothing is stored",
         %{conn: conn, context: context, pool: pool} do
      participant = Factories.insert!(:member, %{email: "pat@uni.test"})
      view = open_tab(conn, context)

      html = search(view, participant.email)

      assert html =~ "Only researcher accounts can be invited."
      refute html =~ "No one found with this email address."
      refute has_element?(view, add_button(participant))

      # A crafted Add for the participant account adds nothing either.
      view
      |> with_target("#researchers_editor")
      |> render_click("add", %{"item" => to_string(participant.id)})

      send(view.pid, {:add_user, %{user: participant}})
      render(view)

      refute Pool.Public.researcher?(pool, participant)
      assert [] = Pool.Public.list_researchers(pool)
    end
  end

  describe "the empty list" do
    test "shows the heading, then the explanation, then the search", %{
      conn: conn,
      context: context,
      researcher: researcher
    } do
      view = open_tab(conn, context)

      assert has_element?(
               view,
               "[data-testid='people-editor-empty']",
               "Researchers on this list can publish studies in this pool. Add them by their email address."
             )

      html = render(view)
      refute html =~ "No researchers yet"

      assert_in_order(html, [
        "Researchers",
        "Researchers on this list can publish studies",
        "Who do you want to add?"
      ])

      search(view, researcher.email)
      click(view, add_button(researcher))

      refute has_element?(view, "[data-testid='people-editor-empty']")
    end
  end

  describe "removing" do
    test "asks to confirm first, then takes the researcher off the list", %{
      conn: conn,
      context: context,
      pool: pool,
      owner: owner,
      researcher: researcher
    } do
      other = Factories.insert!(:creator, %{email: "bob@uni.test"})
      :ok = Pool.Public.add_researcher(pool, researcher, owner)
      :ok = Pool.Public.add_researcher(pool, other, owner)
      view = open_tab(conn, context)

      html = click(view, remove_button(researcher))

      assert html =~ "Remove this researcher?"
      assert Pool.Public.researcher?(pool, researcher)

      html = click(view, "[phx-click='cancel_remove'][phx-value-item='#{researcher.id}']")

      refute html =~ "Remove this researcher?"
      assert Pool.Public.researcher?(pool, researcher)

      click(view, remove_button(researcher))
      # While confirming, the only Remove for the researcher is "I am sure".
      html = click(view, remove_button(researcher))

      refute Pool.Public.researcher?(pool, researcher)
      assert Pool.Public.researcher?(pool, other)
      refute html =~ researcher.email
    end

    test "the last researcher can be removed", %{
      conn: conn,
      context: context,
      pool: pool,
      owner: owner,
      researcher: researcher
    } do
      :ok = Pool.Public.add_researcher(pool, researcher, owner)
      view = open_tab(conn, context)

      click(view, remove_button(researcher))
      click(view, remove_button(researcher))

      refute Pool.Public.researcher?(pool, researcher)
      assert has_element?(view, "[data-testid='people-editor-empty']")
    end

    test "a manager removing themselves gets the same confirmation", %{
      conn: conn,
      context: context,
      pool: pool,
      owner: owner
    } do
      :ok = Pool.Public.add_researcher(pool, owner, owner)
      view = open_tab(conn, context)

      html = click(view, remove_button(owner))

      assert html =~ "Remove this researcher?"
      assert Pool.Public.researcher?(pool, owner)

      click(view, remove_button(owner))

      refute Pool.Public.researcher?(pool, owner)
    end
  end

  describe "someone who can't manage the pool" do
    setup %{pool: pool, owner: owner, researcher: researcher} = ctx do
      :ok = Pool.Public.add_researcher(pool, researcher, owner)
      outsider = Factories.insert!(:creator, %{email: "eve@uni.test"})
      {:ok, ctx} = login(outsider, ctx)
      {:ok, conn: ctx[:conn], outsider: outsider}
    end

    test "sees no list and finds nobody", %{
      conn: conn,
      context: context,
      researcher: researcher,
      outsider: outsider
    } do
      view = open_tab(conn, context)

      refute render(view) =~ researcher.email

      html = search(view, outsider.email)

      assert html =~ "No one found with this email address."
      refute has_element?(view, add_button(outsider))
    end

    test "can't invite with a crafted event", %{
      conn: conn,
      context: context,
      pool: pool,
      outsider: outsider
    } do
      view = open_tab(conn, context)

      view
      |> with_target("#researchers_editor")
      |> render_click("add", %{"item" => to_string(outsider.id)})

      send(view.pid, {:add_user, %{user: outsider}})
      render(view)

      refute Pool.Public.researcher?(pool, outsider)
    end

    test "can't remove with a crafted event", %{
      conn: conn,
      context: context,
      pool: pool,
      researcher: researcher
    } do
      view = open_tab(conn, context)
      editor = with_target(view, "#researchers_editor")

      render_click(editor, "remove", %{"item" => to_string(researcher.id)})
      render_click(editor, "remove", %{"item" => to_string(researcher.id)})
      send(view.pid, {:remove_user, %{user: researcher}})
      render(view)

      assert Pool.Public.researcher?(pool, researcher)
    end
  end

  describe "a manager whose owner role is revoked while the tab is open" do
    test "finds nobody by email any more", %{
      conn: conn,
      context: context,
      pool: pool,
      owner: owner,
      researcher: researcher
    } do
      participant = Factories.insert!(:member, %{email: "pat@uni.test"})
      view = open_tab(conn, context)

      :ok = Org.Public.revoke_owner(pool.org, owner)

      html = search(view, researcher.email)
      assert html =~ "No one found with this email address."
      refute has_element?(view, add_button(researcher))

      html = search(view, participant.email)
      assert html =~ "No one found with this email address."
      refute html =~ "Only researcher accounts can be invited."
    end

    test "gets no new list when another manager changes it", %{
      conn: conn,
      context: context,
      pool: pool,
      owner: owner,
      researcher: researcher
    } do
      other_owner = Factories.insert!(:creator)
      Mica.Authorization.assign_role(other_owner, pool.org, :owner)
      view = open_tab(conn, context)

      :ok = Org.Public.revoke_owner(pool.org, owner)
      :ok = Pool.Public.add_researcher(pool, researcher, other_owner)

      refute render(view) =~ researcher.email
    end
  end

  describe "a removal confirmation left open" do
    test "doesn't come back when that researcher is removed elsewhere and added again", %{
      conn: conn,
      context: context,
      pool: pool,
      owner: owner,
      researcher: researcher
    } do
      :ok = Pool.Public.add_researcher(pool, researcher, owner)
      view = open_tab(conn, context)

      assert click(view, remove_button(researcher)) =~ "Remove this researcher?"

      :ok = Pool.Public.remove_researcher(pool, researcher, owner)
      refute render(view) =~ researcher.email

      :ok = Pool.Public.add_researcher(pool, researcher, owner)
      html = render(view)

      assert html =~ researcher.email
      refute html =~ "Remove this researcher?"
    end
  end

  describe "another open admin page" do
    test "shows an invite and a removal without a reload", %{
      conn: conn,
      context: context,
      researcher: researcher
    } do
      view = open_tab(conn, context)
      other_view = open_tab(conn, context)

      search(view, researcher.email)
      click(view, add_button(researcher))

      assert render(other_view) =~ researcher.email
      assert has_element?(other_view, remove_button(researcher))

      click(view, remove_button(researcher))
      click(view, remove_button(researcher))

      refute render(other_view) =~ researcher.email
      assert has_element?(other_view, "[data-testid='people-editor-empty']")
    end
  end
end
