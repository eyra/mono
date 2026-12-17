defmodule Systems.Alliance.LaunchModel do
  @moduledoc """
  One launch of a participant's task at an Alliance: the launch token's `jti`, the
  questionnaire it named, and when it expires. A result names its launch, so Next can check
  that the result comes from the Alliance it launched and is about the same participant.

  The token's `sub` isn't kept here: it lives only in the satellite of the Alliance's
  sign-in (`Alliance.Public.sub/2`), so deleting that satellite removes it everywhere while
  the launch and its results stay.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias Systems.Account
  alias Systems.Alliance
  alias Systems.Crew

  @type t :: %__MODULE__{}

  schema "alliance_launches" do
    field(:jti, :string)
    field(:questionnaire_id, :string)
    field(:expires_at, :utc_datetime)
    belongs_to(:alliance, Alliance.Model)
    belongs_to(:task, Crew.TaskModel)
    belongs_to(:user, Account.User)
    has_many(:results, Alliance.ResultModel, foreign_key: :launch_id)

    timestamps(updated_at: false)
  end

  @fields ~w(jti questionnaire_id expires_at)a

  def changeset(launch, attrs) do
    launch
    |> cast(attrs, @fields)
    |> validate_required(@fields)
    |> validate_length(:questionnaire_id, max: 255)
    |> unique_constraint(:jti)
  end
end
