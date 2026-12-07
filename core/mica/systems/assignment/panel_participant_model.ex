defmodule Systems.Assignment.PanelParticipantModel do
  @moduledoc """
  The operator's label for a participant a panel's import enrolled on an assignment
  (`core/docs/architecture/panels/csv-import.md`): a free-form handle, per assignment. The
  participation itself is the participant's crew member.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Systems.Account
  alias Systems.Assignment

  schema "assignment_panel_participants" do
    belongs_to(:assignment, Assignment.Model)
    belongs_to(:user, Account.User)
    field(:label, :string)

    timestamps()
  end

  def changeset(participant, attrs), do: cast(participant, attrs, [:label])
end
