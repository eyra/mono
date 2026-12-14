defmodule Systems.Alliance.ResultModel do
  @moduledoc """
  A result an Alliance reported for a launch: `completed`, `incomplete` or `unavailable`,
  with the platform's own `reason`. One per launch and status, so a result that arrives by
  return and by webhook is kept once; `jti` is the result token's, kept against replay and
  unique per Alliance.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias Systems.Alliance

  @statuses [:completed, :incomplete, :unavailable]

  schema "alliance_results" do
    field(:status, Ecto.Enum, values: @statuses)
    field(:reason, :string)
    field(:jti, :string)
    field(:expires_at, :utc_datetime)
    belongs_to(:launch, Alliance.LaunchModel)
    belongs_to(:alliance, Alliance.Model)

    timestamps(updated_at: false)
  end

  def statuses, do: @statuses

  @fields ~w(status reason jti expires_at)a
  @required_fields ~w(status jti expires_at)a

  def changeset(result, attrs) do
    result
    |> cast(attrs, @fields)
    |> validate_required(@required_fields)
    |> unique_constraint([:launch_id, :status])
    |> unique_constraint([:alliance_id, :jti])
  end
end
