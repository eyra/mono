defmodule Systems.Assignment.PanelParticipantModel do
  @moduledoc """
  The operator's label for a participant a panel's import enrolled on an assignment
  (`core/docs/architecture/panels/csv-import.md`): a free-form handle, per assignment. The
  participation itself is the participant's crew member. `deactivated_at` is set when an
  import deactivated them, and cleared when they are made active again, by an import or
  another way (joining through the assignment's link, accepting the consent).
  `enrolled_sub` is the `sub` of a participant whose participation an import created, set
  once and never changed: the assignment's data knows them by it
  (`Assignment.PanelImport.member_sub/2`). It stays `nil` for a participant who joined
  another way, also when a later import lists them, so their id never changes midway.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Systems.Account
  alias Systems.Assignment

  schema "assignment_panel_participants" do
    belongs_to(:assignment, Assignment.Model)
    belongs_to(:user, Account.User)
    field(:label, :string)
    field(:deactivated_at, :utc_datetime)
    field(:enrolled_sub, :string)

    timestamps()
  end

  def changeset(participant, attrs), do: cast(participant, attrs, [:label])
end
