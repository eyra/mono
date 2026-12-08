defmodule Mica.Repo.Migrations.ClearAddDomainMembersOfArchivedOrgs do
  use Ecto.Migration

  # Archiving an organisation now clears its "New members available" next
  # action; this clears the ones left behind by organisations archived before.
  @action "Elixir.Systems.Org.NextActions.AddDomainMembers"

  def up do
    execute("""
    DELETE FROM next_actions
    WHERE action = '#{@action}'
      AND key IN (SELECT 'org:' || id FROM org_nodes WHERE archived_at IS NOT NULL)
    """)
  end

  def down, do: :ok
end
