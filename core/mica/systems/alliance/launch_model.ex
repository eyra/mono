defmodule Systems.Alliance.LaunchModel do
  @moduledoc """
  One launch of a participant's task at an Alliance: the launch token's `jti`, the `sub` and
  questionnaire it named, and when it expires. A result names its launch, so Next can check
  that the result comes from the Alliance it launched and is about the same participant.

  A launch belongs to the participant's user: deleting the account deletes their launches
  and results, and with them the Alliance's `sub` for that person.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias Systems.Account
  alias Systems.Alliance
  alias Systems.Crew

  @type t :: %__MODULE__{}

  schema "alliance_launches" do
    field(:jti, :string)
    field(:sub, :string)
    field(:questionnaire_id, :string)
    field(:expires_at, :utc_datetime)
    belongs_to(:alliance, Alliance.Model)
    belongs_to(:task, Crew.TaskModel)
    belongs_to(:user, Account.User)
    has_many(:results, Alliance.ResultModel, foreign_key: :launch_id)

    timestamps(updated_at: false)
  end

  @fields ~w(jti sub questionnaire_id expires_at)a

  def changeset(launch, attrs) do
    launch
    |> cast(attrs, @fields)
    |> validate_required(@fields)
    |> validate_length(:sub, max: 255)
    |> validate_length(:questionnaire_id, max: 255)
    |> unique_constraint(:jti)
  end
end
