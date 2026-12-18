defmodule Systems.Assignment.ParticipantReport do
  @moduledoc """
  A participant's report of a technical problem with one of their tasks, such as an app
  that stopped before they finished. Support gets it in AppSignal: every report is one
  occurrence of the error "Participant report" in the namespace `participant_report`, so
  all reports add up in one incident.

  A report holds only Next's own ids, taken from the server, never from the browser: no
  affiliate identifier, panel sub, email address, name, request parameters or session.
  AppSignal adds the app's revision and the time.

  A participant sends at most 3 reports per crew task per clock hour; above that,
  `report/2` sends nothing.
  """

  alias Systems.Assignment
  alias Systems.Crew
  alias Systems.Rate
  alias Systems.Workflow

  @doc "Sends one report with its tags to the place support reads it."
  @callback send_report(tags :: %{atom() => String.t() | integer() | boolean()}) :: any()

  @limit 3
  @window_seconds 60 * 60
  @host_tags [:tool_id, :platform]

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
  Sends the report, with `host_tags` from the view that shows Report: only `tool_id` and
  `platform` are kept, so a host can't replace an id or add another value. Returns
  `:rate_limited` without sending when the participant already sent #{@limit} reports
  about this crew task in this clock hour (a fixed window, so up to #{2 * @limit} can
  arrive around the turn of an hour).
  """
  @spec report(context(), map()) :: :sent | :rate_limited
  def report(%{user_id: user_id, crew_task_id: crew_task_id} = context, host_tags) do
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

  defp tags(context, host_tags) do
    host_tags
    |> Map.take(@host_tags)
    |> Map.merge(context)
    |> Map.merge(member_tags(context))
    |> Map.reject(fn {_key, value} -> is_nil(value) end)
  end

  # An assignment deleted while its page was open still gets its report, without these
  defp member_tags(%{assignment_id: assignment_id, user_id: user_id}) do
    case Assignment.Public.get(assignment_id, [:crew]) do
      %{crew: crew} = assignment ->
        %{
          crew_member_id: crew_member_public_id(crew, user_id),
          tester: Assignment.Public.tester?(assignment, user_id)
        }

      nil ->
        %{}
    end
  end

  defp crew_member_public_id(crew, user_id) do
    case Crew.Public.member(crew, user_id) do
      %{public_id: public_id} -> public_id
      nil -> nil
    end
  end

  defp sink, do: Mica.Env.get(:participant_report_sink, Assignment.ParticipantReport.AppSignal)
end
