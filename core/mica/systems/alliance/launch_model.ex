defmodule Systems.Alliance.LaunchModel do
  @moduledoc """
  One launch of a participant's task at an Alliance: the launch token's `jti`, the `sub` and
  questionnaire it named, and when it expires. A result names its launch, so Next can check
  that the result comes from the Alliance it launched and is about the same participant.
  """
  use Ecto.Schema
  import Ecto.Changeset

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
    has_many(:results, Alliance.ResultModel, foreign_key: :launch_id)

    timestamps(updated_at: false)
  end

  @fields ~w(jti sub questionnaire_id expires_at)a

  def changeset(launch, attrs) do
    launch
    |> cast(attrs, @fields)
    |> validate_required(@fields)
    |> unique_constraint(:jti)
  end
end
