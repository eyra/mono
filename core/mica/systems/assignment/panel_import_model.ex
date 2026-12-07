defmodule Systems.Assignment.PanelImportModel do
  @moduledoc """
  The audit of one applied panel import (`core/docs/architecture/panels/csv-import.md`): who
  imported, when, the file's hash, the change the operator saw before confirming
  (`previewed`) and the change that was applied (`applied`). Both changes are the counts of
  `Systems.Assignment.PanelImport.summary/1`.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Systems.Account
  alias Systems.Assignment

  schema "assignment_panel_imports" do
    belongs_to(:assignment, Assignment.Model)
    belongs_to(:imported_by, Account.User)
    field(:identity_provider, :string)
    field(:file_name, :string)
    field(:file_hash, :string)
    field(:previewed, :map)
    field(:applied, :map)

    timestamps(updated_at: false)
  end

  @fields ~w(identity_provider file_name file_hash previewed applied)a
  @required ~w(identity_provider file_hash previewed applied)a

  def changeset(import, attrs) do
    import
    |> cast(attrs, @fields)
    |> validate_required(@required)
  end
end
