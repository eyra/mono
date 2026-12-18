defmodule Systems.Assignment.ParticipantReport do
  @moduledoc """
  A participant's report of a technical problem with one of their tasks, such as an app
  that stopped before they finished. Support gets it in AppSignal: every report is one
  occurrence of the error "Participant report" in the namespace `participant_report`, so
  all reports add up in one incident.

  A report holds only Next's own ids, taken from the server, never from the browser: no
  affiliate identifier, panel sub, email address, name, request parameters or session.
  AppSignal adds the app's revision and the time.

  A participant sends at most 3 reports per crew task per hour; above that, `report/2`
  sends nothing.
  """

  alias Systems.Assignment
  alias Systems.Crew
  alias Systems.Rate
  alias Systems.Workflow

  @doc "Sends one report with its tags to the place support reads it."
  @callback send_report(tags :: %{atom() => String.t() | integer() | boolean()}) :: any()

  @limit 3
  @window_seconds 60 * 60

  @type context :: %{
          assignment_id: integer(),
          workflow_item_id: integer(),
          crew_task_id: integer(),
          user_id: integer()
        }

  @doc """
  The context of a report about the participant's crew task. The crew member and whether
  the participant is a tester are looked up when a report is sent.
  """
  def context(
        %Assignment.Model{id: assignment_id},
        %{id: user_id},
        %Workflow.ItemModel{id: workflow_item_id},
        %Crew.TaskModel{id: crew_task_id}
      ) do
    %{
      assignment_id: assignment_id,
      workflow_item_id: workflow_item_id,
      crew_task_id: crew_task_id,
      user_id: user_id
    }
  end

  @doc """
  Sends the report, with `host_tags` from the view that shows Report, such as `tool_id`
  and `platform`. Returns `:rate_limited` without sending when the participant already
  sent #{@limit} reports about this crew task this hour.
  """
  @spec report(context(), map()) :: :sent | :rate_limited
  def report(%{user_id: user_id, crew_task_id: crew_task_id} = context, host_tags \\ %{}) do
    count =
      Rate.Public.increment_counter(
        "participant_report:#{user_id}:#{crew_task_id}",
        @window_seconds
      )

    if count <= @limit do
      context |> tags(host_tags) |> sink().send_report()
      :sent
    else
      :rate_limited
    end
  end

  defp tags(%{assignment_id: assignment_id, user_id: user_id} = context, host_tags) do
    %{crew: crew} = assignment = Assignment.Public.get!(assignment_id, [:crew])

    crew_member_id =
      case Crew.Public.member(crew, user_id) do
        %{public_id: public_id} -> public_id
        nil -> nil
      end

    context
    |> Map.merge(host_tags)
    |> Map.merge(%{
      crew_member_id: crew_member_id,
      tester: Assignment.Public.tester?(assignment, user_id)
    })
    |> Map.reject(fn {_key, value} -> is_nil(value) end)
  end

  defp sink, do: Mica.Env.get(:participant_report_sink, Assignment.ParticipantReport.AppSignal)
end
