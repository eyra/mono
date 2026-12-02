defmodule Next.Systems.Liss.Public do
  @moduledoc "The `liss` profile and the questionnaires of a LISS member."

  import Ecto.Query

  alias Mica.Repo
  alias Systems.Account
  alias Systems.Assignment
  alias Systems.Crew

  def profile, do: "liss"

  def member?(%Account.User{} = user), do: Account.Public.has_profile?(user, profile())

  @doc """
  The published assignments the user is a participant of (the LISS CSV import puts
  them there), the most recent first, as `{available, finished}`. Finished: the user
  has tasks and finished all of them. Three queries, however many there are.
  """
  def questionnaires(%Account.User{} = user) do
    assignments =
      user
      |> Assignment.Public.list_by_participant([:info])
      |> Enum.filter(&match?(%{status: :online}, &1))
      |> Enum.sort_by(fn %{id: id} -> id end, :desc)

    finished = finished_crews(user, Enum.map(assignments, fn %{crew_id: id} -> id end))
    Enum.split_with(assignments, fn %{crew_id: crew_id} -> crew_id not in finished end)
  end

  # The crews in which the user has tasks and none of them is pending, as
  # `Crew.Public.tasks_finished?/1` counts them, of the user's own tasks that haven't expired.
  defp finished_crews(%Account.User{id: user_id}, crew_ids) do
    from(t in Crew.TaskModel,
      join: n in assoc(t, :auth_node),
      join: r in assoc(n, :role_assignments),
      where:
        t.crew_id in ^crew_ids and not t.expired and r.role == :owner and
          r.principal_id == ^user_id,
      group_by: t.crew_id,
      having: fragment("bool_and(? <> 'pending')", t.status),
      select: t.crew_id
    )
    |> Repo.all()
    |> MapSet.new()
  end
end
