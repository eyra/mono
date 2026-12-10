defmodule Mica.Repo.Migrations.AddEnrolledSubToAssignmentPanelParticipants do
  use Ecto.Migration

  # The `sub` of a participant whose participation a panel's import created: the
  # participant export and the names of their donated files show it instead of the Next id
  # (`Systems.Assignment.PanelImport.member_sub/2`). Set once, never changed; `nil` for a
  # participant who joined another way. Rows from before stay `nil`: whether an import
  # created their participation isn't recorded, so they keep the Next id they have.
  def change do
    alter table(:assignment_panel_participants) do
      add(:enrolled_sub, :string)
    end
  end
end
