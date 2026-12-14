defmodule MicaSaas.Systems.Admin.OrgViewTest do
  use MicaSaasWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  alias Mica.Factories
  alias Frameworks.Concept.LiveContext
  alias Systems.Admin
  alias Systems.Org

  describe "OrgView" do
    setup ctx do
      user = Factories.insert!(:member, %{email: "admin1@example.org"})
      {:ok, ctx} = login(user, ctx)

      {:ok, %{org: org}} =
        Org.Public.create_node(
          ["view", "test"],
          [{:en, "VIEW"}, {:nl, "VIEW"}],
          [{:en, "View Test Org"}, {:nl, "View Test Org"}]
        )

      org = Org.Public.get_node!(org.id, Org.NodeModel.preload_graph(:full))

      context =
        LiveContext.new(%{
          current_user: user,
          locale: :en,
          is_admin?: true
        })

      conn = ctx[:conn] |> Map.put(:request_path, "/admin/orgs")

      {:ok, conn: conn, user: user, org: org, context: context}
    end

    test "renders org view", %{conn: conn, context: context} do
      {:ok, view, _html} =
        live_isolated(conn, Admin.OrgView, session: %{"live_context" => context})

      assert view |> has_element?("[data-testid='org-view']")
    end

    test "renders title", %{conn: conn, context: context} do
      {:ok, view, _html} =
        live_isolated(conn, Admin.OrgView, session: %{"live_context" => context})

      assert view |> has_element?("[data-testid='org-title']")
    end

    test "handle_item_click redirects to org page", %{conn: conn, org: org, context: context} do
      {:ok, view, _html} =
        live_isolated(conn, Admin.OrgView, session: %{"live_context" => context})

      assert {:error, {:live_redirect, %{to: path}}} =
               view |> render_click("handle_item_click", %{"item" => org.id})

      assert path == "/org/node/#{org.id}"
    end

    test "create_org event creates new org and navigates", %{conn: conn, context: context} do
      {:ok, view, _html} =
        live_isolated(conn, Admin.OrgView, session: %{"live_context" => context})

      assert {:error, {:live_redirect, %{to: path}}} =
               view |> render_click("create_org")

      assert path =~ "/org/node/"
    end

    test "card_clicked navigates to org", %{conn: conn, org: org, context: context} do
      {:ok, view, _html} =
        live_isolated(conn, Admin.OrgView, session: %{"live_context" => context})

      assert {:error, {:live_redirect, %{to: path}}} =
               view |> render_click("card_clicked", %{"item" => org.id})

      assert path == "/org/node/#{org.id}"
    end

    test "archive_org archives organisation", %{conn: conn, org: org, context: context} do
      {:ok, view, _html} =
        live_isolated(conn, Admin.OrgView, session: %{"live_context" => context})

      _ = view |> render_click("archive_org", %{"item" => "#{org.id}"})

      updated_org = Org.Public.get_node!(org.id)
      assert updated_org.archived_at != nil
    end

    test "setup_admins presents modal", %{conn: conn, org: org, context: context} do
      {:ok, view, _html} =
        live_isolated(conn, Admin.OrgView, session: %{"live_context" => context})

      _ = view |> render_click("setup_admins", %{"item" => "#{org.id}"})

      assert view |> has_element?("[data-testid='org-view']")
    end

    test "show_archived presents modal", %{conn: conn, context: context} do
      {:ok, view, _html} =
        live_isolated(conn, Admin.OrgView, session: %{"live_context" => context})

      _ = view |> render_click("show_archived")

      assert view |> has_element?("[data-testid='org-view']")
    end

    # Regression coverage for FX#9905887344 — the AddDomainMembers banner
    # on Admin.OrgView must disappear without a manual refresh when the
    # NextAction is cleared (e.g. because the user's :owner role was
    # revoked in another session).
    test "AddDomainMembers banner disappears live when the NextAction is cleared",
         %{conn: conn, user: user, org: org, context: context} do
      Systems.NextAction.Public.create_next_action(
        user,
        Systems.Org.NextActions.AddDomainMembers,
        key: "org:#{org.id}",
        params: %{org_id: org.id, org_name: "Test Org", domains: "test-domain.test"}
      )

      {:ok, view, html} =
        live_isolated(conn, Admin.OrgView, session: %{"live_context" => context})

      assert html =~ "Manage members"

      Systems.NextAction.Public.clear_next_action(
        user,
        Systems.Org.NextActions.AddDomainMembers,
        key: "org:#{org.id}"
      )

      refute render(view) =~ "Manage members"
    end

    test "the yellow New members banner has a black Manage members button",
         %{conn: conn, user: user, org: org, context: context} do
      Systems.NextAction.Public.create_next_action(
        user,
        Systems.Org.NextActions.AddDomainMembers,
        key: "org:#{org.id}",
        params: %{org_id: org.id, org_name: "Test Org", domains: "test-domain.test"}
      )

      {:ok, view, _html} =
        live_isolated(conn, Admin.OrgView, session: %{"live_context" => context})

      assert has_element?(
               view,
               ".bg-tertiary .prism-button.prism-button--primary.prism-button--neutral",
               "Manage members"
             )
    end

    test "clicking Manage members clears the New members banner and opens the organisation",
         %{conn: conn, user: user, org: org, context: context} do
      Systems.NextAction.Public.create_next_action(
        user,
        Systems.Org.NextActions.AddDomainMembers,
        key: "org:#{org.id}",
        params: %{org_id: org.id, org_name: "Test Org", domains: "test-domain.test"}
      )

      {:ok, view, _html} =
        live_isolated(conn, Admin.OrgView, session: %{"live_context" => context})

      [href] =
        view
        |> element(".bg-tertiary a[data-method='post']", "Manage members")
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("a")
        |> LazyHTML.attribute("href")

      assert redirected_to(post(conn, href)) == "/org/node/#{org.id}"

      assert Systems.NextAction.Public.list_next_actions_by_type(
               user,
               Systems.Org.NextActions.AddDomainMembers
             ) == []
    end

    test "shows the research-institute tag", %{
      conn: conn,
      user: admin,
      org: org,
      context: context
    } do
      {:ok, _} = Org.Public.mark_research_institute(org, true, admin)

      {:ok, _view, html} =
        live_isolated(conn, Admin.OrgView, session: %{"live_context" => context})

      assert html =~ "Research institute"
    end
  end

  describe "OrgView for an organisation owner" do
    setup ctx do
      owner = Factories.insert!(:creator)
      {:ok, ctx} = login(owner, ctx)
      org = Factories.insert!(:org_node, %{identifier: ["owner_view_org"]})
      :ok = Org.Public.assign_owner(org, owner)
      org = Org.Public.get_node!(org.id, Org.NodeModel.preload_graph(:full))

      context =
        LiveContext.new(%{
          current_user: owner,
          locale: :en,
          is_admin?: false
        })

      conn = ctx[:conn] |> Map.put(:request_path, "/admin/orgs")
      {:ok, conn: conn, owner: owner, org: org, context: context}
    end

    test "a crafted create_org creates nothing", %{conn: conn, context: context} do
      {:ok, view, _html} =
        live_isolated(conn, Admin.OrgView, session: %{"live_context" => context})

      count = length(Org.Public.list_all_nodes([]))
      render_click(view, "create_org")

      assert length(Org.Public.list_all_nodes([])) == count
    end

    test "a crafted archive_org archives nothing", %{conn: conn, org: org, context: context} do
      {:ok, view, _html} =
        live_isolated(conn, Admin.OrgView, session: %{"live_context" => context})

      render_click(view, "archive_org", %{"item" => "#{org.id}"})

      refute Org.NodeModel.archived?(Org.Public.get_node!(org.id))
    end
  end
end
