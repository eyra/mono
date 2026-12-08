defmodule Mica.Repo.Migrations.CreateAlliances do
  use Ecto.Migration

  def change do
    # An organisation's external platform that is also its members' sign-in: Next sends a
    # participant there with a signed launch token and gets a signed result back.
    create table(:alliances) do
      add(:org_id, references(:org_nodes, on_delete: :delete_all), null: false)
      add(:name, :string, null: false)
      add(:identity_provider, :string, null: false)
      add(:launch_url, :string, null: false)
      add(:audience, :string, null: false)
      add(:issuer, :string, null: false)
      add(:result_jwks_url, :string)
      add(:result_jwks, :map)
      timestamps()
    end

    create(index(:alliances, [:org_id]))
    create(unique_index(:alliances, [:issuer]))
    create(unique_index(:alliances, [:audience]))

    alter table(:alliance_tools) do
      add(:alliance_id, references(:alliances, on_delete: :nilify_all))
      add(:questionnaire_id, :string)
    end

    create(index(:alliance_tools, [:alliance_id]))

    create table(:alliance_launches) do
      add(:jti, :string, null: false)
      add(:alliance_id, references(:alliances, on_delete: :delete_all), null: false)
      add(:task_id, references(:crew_tasks, on_delete: :delete_all), null: false)
      # The participant: a launch names them by the Alliance's `sub`, so it goes, with its
      # results, when their account goes
      add(:user_id, references(:users, on_delete: :delete_all), null: false)
      add(:sub, :string, null: false)
      add(:questionnaire_id, :string, null: false)
      add(:expires_at, :utc_datetime, null: false)
      timestamps(updated_at: false)
    end

    create(unique_index(:alliance_launches, [:jti]))
    create(index(:alliance_launches, [:task_id]))
    create(index(:alliance_launches, [:user_id]))
    create(index(:alliance_launches, [:alliance_id]))

    create table(:alliance_results) do
      add(:launch_id, references(:alliance_launches, on_delete: :delete_all), null: false)
      add(:status, :string, null: false)
      # The Alliance chooses both; text, so a long one can't make the insert fail
      add(:reason, :text)
      add(:jti, :text, null: false)
      add(:expires_at, :utc_datetime, null: false)
      timestamps(updated_at: false)
    end

    create(unique_index(:alliance_results, [:launch_id, :status]))
    create(unique_index(:alliance_results, [:jti]))
  end
end
