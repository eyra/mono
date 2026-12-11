defmodule MicaSaas.Systems.Org.ArchiveModalViewTest do
  use MicaSaasWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Mica.Factories
  alias Systems.Org

  describe "ArchiveModalView" do
    setup ctx do
      user = Factories.insert!(:creator)
      {:ok, ctx} = login(user, ctx)
      conn = ctx[:conn] |> Map.put(:request_path, "/admin/archived")
      {:ok, conn: conn, user: user}
    end

    test "renders modal with title", %{conn: conn} do
      {:ok, view, _html} =
        live_isolated(conn, Org.ArchiveModalView,
          session: %{
            "locale" => "en"
          }
        )

      assert has_element?(view, "[data-testid='archived-orgs-modal']")
    end

    test "renders archived organisations", %{conn: conn} do
      _archived =
        Factories.insert!(:org_node, %{
          identifier: ["archived_view_test"],
          archived_at: DateTime.utc_now() |> DateTime.truncate(:second)
        })

      {:ok, view, _html} =
        live_isolated(conn, Org.ArchiveModalView,
          session: %{
            "locale" => "en"
          }
        )

      assert has_element?(view, "[data-testid='archived-org-list']")
      assert has_element?(view, "[data-testid='archived-org-item']")
    end

    test "restore_org event restores organisation", %{conn: conn} do
      archived_org =
        Factories.insert!(:org_node, %{
          identifier: ["restore_view_test"],
          archived_at: DateTime.utc_now() |> DateTime.truncate(:second)
        })

      {:ok, view, _html} =
        live_isolated(conn, Org.ArchiveModalView,
          session: %{
            "locale" => "en"
          }
        )

      # Initially archived
      assert Org.Public.get_node!(archived_org.id).archived_at != nil

      # Trigger restore
      view |> render_click("restore_org", %{"item" => to_string(archived_org.id)})

      # Now restored
      assert Org.Public.get_node!(archived_org.id).archived_at == nil
    end

    # Regression coverage for FX#10587023835: the system admin who restores an
    # organisation sees its "New members available" banner again right away.
    test "restore_org gives the restoring user the banner when domain-matched users exist",
         %{conn: conn, user: user} do
      archived_org =
        Factories.insert!(:org_node, %{
          identifier: ["restore_banner_test"],
          domains: ["restore-banner.test"],
          archived_at: DateTime.utc_now() |> DateTime.truncate(:second)
        })

      _candidate = Factories.insert!(:member, %{email: "candidate@restore-banner.test"})

      {:ok, view, _html} =
        live_isolated(conn, Org.ArchiveModalView, session: %{"locale" => "en"})

      view |> render_click("restore_org", %{"item" => to_string(archived_org.id)})

      assert [_] =
               Systems.NextAction.Public.list_next_actions_by_type(
                 user,
                 Org.NextActions.AddDomainMembers
               )
    end
  end
end
