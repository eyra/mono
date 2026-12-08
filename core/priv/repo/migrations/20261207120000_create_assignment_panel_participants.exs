defmodule Mica.Repo.Migrations.CreateAssignmentPanelParticipants do
  use Ecto.Migration

  # A panel's CSV import (core/docs/architecture/panels/csv-import.md) enrolls members by the
  # `sub` of the panel's sign-in, before they ever sign in: their satellite row has no email
  # until then. An import itself is not recorded.
  #
  # Rolling back drops the labels, and needs every Centerdata satellite to have an email
  # again.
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
      # Set when an import deactivated the participant, and cleared when they are made
      # active again: only those does a later import make active again. A participation
      # that ended another way (such as a declined consent) stays ended.
      add(:deactivated_at, :utc_datetime)

      timestamps()
    end

    create(unique_index(:assignment_panel_participants, [:assignment_id, :user_id]))
    create(index(:assignment_panel_participants, [:user_id]))
  end
end
