defmodule Mica.Repo.Migrations.CreateAssignmentPanelImports do
  use Ecto.Migration

  # A panel's CSV import (core/docs/architecture/panels/csv-import.md) enrolls members by the
  # `sub` of the panel's sign-in, before they ever sign in: their satellite row has no email
  # until then.
  #
  # Rolling back drops the labels and the import audits, and needs every Centerdata satellite
  # to have an email again.
  def change do
    alter table(:centerdata_user) do
      modify(:email, :string, null: true, from: {:string, null: false})
    end

    # The operator's label for a participant an import enrolled, per assignment. The
    # participation itself is the crew member: an import never deletes either.
    create table(:assignment_panel_participants) do
      add(:assignment_id, references(:assignments, on_delete: :delete_all), null: false)
      add(:user_id, references(:users, on_delete: :delete_all), null: false)
      add(:label, :text)
      # Set when an import deactivated the participant: only those does a later import make
      # active again. A participation that ended another way (declined, rejected, screened
      # out) stays ended.
      add(:deactivated_at, :utc_datetime)

      timestamps()
    end

    create(unique_index(:assignment_panel_participants, [:assignment_id, :user_id]))
    create(index(:assignment_panel_participants, [:user_id]))

    # One row per applied import: who, when, the file's hash, the change the operator saw
    # and the change that was applied.
    create table(:assignment_panel_imports) do
      add(:assignment_id, references(:assignments, on_delete: :delete_all), null: false)
      add(:imported_by_id, references(:users, on_delete: :nilify_all))
      add(:identity_provider, :string, null: false)
      add(:file_name, :string)
      add(:file_hash, :string, null: false)
      add(:previewed, :map, null: false)
      add(:applied, :map, null: false)

      timestamps(updated_at: false)
    end

    create(index(:assignment_panel_imports, [:assignment_id]))
    create(index(:assignment_panel_imports, [:imported_by_id]))
  end
end
