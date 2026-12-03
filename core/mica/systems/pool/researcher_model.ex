defmodule Systems.Pool.ResearcherModel do
  @moduledoc """
  Records who invited a researcher to a pool's researcher list and when, and
  once the researcher is removed, who removed them and when. The `:beneficiary`
  role on the pool's auth node is the place on the list itself; this record is
  its history. A researcher invited again gets a new record.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias Systems.Account.User
  alias Systems.Pool

  schema "pool_researchers" do
    belongs_to(:pool, Pool.Model)
    belongs_to(:user, User)
    belongs_to(:invited_by, User)
    field(:removed_at, :utc_datetime)
    belongs_to(:removed_by, User)

    timestamps()
  end

  def invite_changeset(%Pool.Model{id: pool_id}, %User{id: user_id}, %User{id: invited_by_id}) do
    %__MODULE__{}
    |> change(%{pool_id: pool_id, user_id: user_id, invited_by_id: invited_by_id})
    |> unique_constraint([:pool_id, :user_id], name: :pool_researchers_current_index)
  end
end
