defmodule Mica.Repo.Migrations.AddPayInGroundsToTransactions do
  use Ecto.Migration

  # Each pay-in records the license and the research-institute membership it
  # was made under. Both stay empty on pay-ins made before this migration, and
  # when the license or membership row is deleted along with its user or
  # organisation.
  #
  # Members added before org_memberships existed have no row to point to, so
  # every current :member role on an organisation gets one here: added by no
  # one, from the moment the role was granted. Rolling back drops the two
  # columns and keeps those rows; migrating up again adds none twice.
  def up do
    alter table(:transactions) do
      add(:license_id, references(:licenses, on_delete: :nilify_all))
      add(:org_membership_id, references(:org_memberships, on_delete: :nilify_all))
    end

    create(index(:transactions, [:license_id]))
    create(index(:transactions, [:org_membership_id]))

    execute("""
    INSERT INTO org_memberships (org_id, user_id, inserted_at, updated_at)
    SELECT DISTINCT ON (node.id, ra.principal_id)
      node.id, ra.principal_id, ra.inserted_at, ra.inserted_at
    FROM authorization_role_assignments ra
    JOIN org_nodes node ON node.auth_node_id = ra.node_id
    JOIN users u ON u.id = ra.principal_id
    WHERE ra.role = 'member'
      AND NOT EXISTS (
        SELECT 1 FROM org_memberships m
        WHERE m.org_id = node.id AND m.user_id = ra.principal_id AND m.removed_at IS NULL
      )
    ORDER BY node.id, ra.principal_id, ra.inserted_at
    """)
  end

  def down do
    alter table(:transactions) do
      remove(:org_membership_id)
      remove(:license_id)
    end
  end
end
