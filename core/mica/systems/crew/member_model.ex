defmodule Systems.Crew.MemberModel do
  @moduledoc """
  The schema for a participant.

  A panel's CSV import (`Systems.Assignment.PanelImport`) keeps two fields here:
  `label`, the operator's free-form handle for the participant, and `deactivated_at`, set
  when an import deactivated (expired) them and cleared when they are made active again, by
  an import or another way (`reset/2`). Only a participant an import deactivated is made
  active again by a later import. `expired` keeps its own meaning.
  """
  use Ecto.Schema
  import Ecto.Changeset
  alias Systems.Crew
  alias Systems.Account.User

  schema "crew_members" do
    field(:public_id, :integer)
    field(:expire_at, :naive_datetime)
    field(:expired, :boolean, default: false)
    field(:label, :string)
    field(:deactivated_at, :utc_datetime)

    belongs_to(:crew, Crew.Model)
    belongs_to(:user, User)

    timestamps()
  end

  @fields ~w(public_id expire_at expired)a

  @doc false
  def changeset(member, attrs \\ %{}) do
    member
    |> cast(attrs, @fields)
  end

  def reset(member, expire_at) do
    member
    |> changeset(%{expired: false, expire_at: expire_at})
    |> put_change(:deactivated_at, nil)
  end
end
