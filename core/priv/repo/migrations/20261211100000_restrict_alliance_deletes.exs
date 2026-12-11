defmodule Mica.Repo.Migrations.RestrictAllianceDeletes do
  use Ecto.Migration

  def change do
    # An Alliance can't be deleted while it has tasks or launches: its tasks would turn into
    # plain links that complete without a result, and its launches and results, the history
    # of who took which questionnaire, would go. An organisation can't be deleted while it
    # has an Alliance.
    alter table(:alliances) do
      modify(:org_id, references(:org_nodes, on_delete: :restrict),
        null: false,
        from: {references(:org_nodes, on_delete: :delete_all), null: false}
      )
    end

    alter table(:alliance_tools) do
      modify(:alliance_id, references(:alliances, on_delete: :restrict),
        from: references(:alliances, on_delete: :nilify_all)
      )
    end

    alter table(:alliance_launches) do
      modify(:alliance_id, references(:alliances, on_delete: :restrict),
        null: false,
        from: {references(:alliances, on_delete: :delete_all), null: false}
      )
    end

    # A result's jti is unique per Alliance, not across Alliances: one Alliance's IDs can't
    # block another's.
    alter table(:alliance_results) do
      add(:alliance_id, references(:alliances, on_delete: :restrict))
    end

    execute(
      """
      UPDATE alliance_results AS result SET alliance_id = launch.alliance_id
      FROM alliance_launches AS launch WHERE launch.id = result.launch_id
      """,
      ""
    )

    alter table(:alliance_results) do
      modify(:alliance_id, :bigint, null: false, from: {:bigint, null: true})
    end

    drop(unique_index(:alliance_results, [:jti]))
    create(unique_index(:alliance_results, [:alliance_id, :jti]))
  end
end
