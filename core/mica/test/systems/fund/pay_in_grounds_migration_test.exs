defmodule Systems.Fund.PayInGroundsMigrationTest do
  use Mica.DataCase, async: false

  import Ecto.Query, warn: false

  alias Systems.Org

  @version 20_261_202_120_000
  @migration Mica.Repo.Migrations.AddPayInGroundsToTransactions
  @migration_file "priv/repo/migrations/20261202120000_add_pay_in_grounds_to_transactions.exs"

  setup_all do
    unless Code.ensure_loaded?(@migration), do: Code.compile_file(@migration_file)
    :ok
  end

  setup do
    %{
      admin: Factories.insert!(:admin, %{email: "admin1@example.org"}),
      org: Factories.insert!(:org_node, %{identifier: ["grounds_migration_org"]}),
      user: Factories.insert!(:member)
    }
  end

  describe "up" do
    test "indexes the license and the membership a pay-in rests on" do
      migrate_down()
      migrate_up()

      assert indexed?("transactions", "license_id")
      assert indexed?("transactions", "org_membership_id")
    end

    test "records a membership for a member added before memberships were recorded",
         %{org: org, user: user} do
      :ok = Mica.Authorization.assign_role(user, org, :member)

      migrate_down()
      migrate_up()

      assert [%Org.MembershipModel{added_by_id: nil, removed_at: nil}] = memberships(org, user)
    end

    test "adds no second membership for a member with a current one",
         %{admin: admin, org: org, user: user} do
      :ok = Org.Public.add_member(org, user, admin)

      migrate_down()
      migrate_up()

      assert [%Org.MembershipModel{added_by_id: added_by_id}] = memberships(org, user)
      assert added_by_id == admin.id
    end

    test "records no membership for a removed member", %{admin: admin, org: org, user: user} do
      :ok = Org.Public.add_member(org, user, admin)
      Org.Public.remove_member(org, user, admin)

      migrate_down()
      migrate_up()

      assert [%Org.MembershipModel{removed_at: %DateTime{}}] = memberships(org, user)
    end
  end

  defp memberships(%{id: org_id}, %{id: user_id}) do
    from(m in Org.MembershipModel, where: m.org_id == ^org_id and m.user_id == ^user_id)
    |> Repo.all()
  end

  defp indexed?(table, column) do
    %{rows: rows} =
      Repo.query!(
        """
        SELECT 1 FROM pg_index i
        JOIN pg_class t ON t.oid = i.indrelid
        JOIN pg_attribute a ON a.attrelid = t.oid AND a.attnum = i.indkey[0]
        WHERE t.relname = $1 AND a.attname = $2 AND i.indnatts = 1
        """,
        [table, column]
      )

    rows != []
  end

  defp migrate_down do
    :ok = Ecto.Migrator.down(Repo, @version, @migration, log: false, migration_lock: false)
  end

  defp migrate_up do
    :ok = Ecto.Migrator.up(Repo, @version, @migration, log: false, migration_lock: false)
  end
end
