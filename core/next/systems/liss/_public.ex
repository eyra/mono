defmodule Next.Systems.Liss.Public do
  @moduledoc "The `liss` profile and the questionnaires of a LISS member."

  alias Systems.Account
  alias Systems.Assignment
  alias Systems.Crew

  def profile, do: "liss"

  def member?(%Account.User{} = user), do: Account.Public.has_profile?(user, profile())

  @doc """
  The published assignments the user is a participant of (the LISS CSV import puts
  them there), the most recent first, as `{available, finished}`. Finished: the user
  has tasks and finished all of them.
  """
  # ponytail: two queries per assignment; a member has a handful, batch them if that grows.
  def questionnaires(%Account.User{} = user) do
    user
    |> Assignment.Public.list_by_participant([:info, :crew])
    |> Enum.filter(&match?(%{status: :online}, &1))
    |> Enum.sort_by(fn %{id: id} -> id end, :desc)
    |> Enum.split_with(&(not finished?(&1, user)))
  end

  defp finished?(%Assignment.Model{crew: crew}, user) do
    case Crew.Public.list_tasks_for_user(crew, user) do
      [] -> false
      tasks -> Crew.Public.tasks_finished?(Enum.map(tasks, fn %{id: id} -> id end))
    end
  end
end
