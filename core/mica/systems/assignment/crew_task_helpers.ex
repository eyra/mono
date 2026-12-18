defmodule Systems.Assignment.CrewTaskHelpers do
  use Gettext, backend: MicaWeb.Gettext
  use Mica.FeatureFlags

  alias Systems.Assignment
  alias Systems.Crew
  alias Systems.Workflow

  @type socket :: Phoenix.LiveView.Socket.t()
  @callback handle_tool_completed(socket()) :: socket()
  @callback handle_tool_initialized(socket()) :: socket()

  @support_email "support@eyra.co"

  def map_item({%{id: id, title: title, group: group, description: description}, task}) do
    %{id: id, title: title, description: description, group: group, status: task_status(task)}
  end

  def task_status(%{status: status}), do: status
  def task_status(_), do: :pending

  @doc """
  The recovery context of the participant's task: the scope of its attempts, and how its
  start page reaches support after an unfinished attempt. With the `participant_report`
  flag on, `report` is the context of a participant report (`Assignment.ParticipantReport`)
  and the start page offers Report; otherwise it's nil and the start page offers the
  support email.
  """
  def recovery_context(assignment, user, {workflow_item, task}) do
    %{
      scope: "#{user.id}:#{assignment.id}:#{task.id}",
      on_entry:
        if(task.status in Crew.TaskStatus.finished_states(), do: :clear_previous, else: :check),
      support_url: support_url(assignment, workflow_item, task),
      report:
        if(feature_enabled?(:participant_report),
          do: Assignment.ParticipantReport.context(assignment, user, workflow_item, task)
        )
    }
  end

  def recovery_context(_assignment, _user, nil), do: nil

  @doc """
  Identifies one participant's task: their crew task, which belongs to the assignment's
  own crew. It stays the same across reloads and tabs, and differs for another
  participant, another task and another assignment, a copy included. The Feldspar tool
  view gives a Tool a keyed hash of it, not the id.
  """
  def participant_task(%Crew.TaskModel{id: id}), do: Integer.to_string(id)

  defp support_url(assignment, workflow_item, task) do
    body =
      Enum.join(
        [
          dgettext("eyra-support", "recovery.description"),
          dgettext("eyra-support", "recovery.task", task_name: workflow_item.title),
          "assignment_id: #{assignment.id}",
          "task_id: #{task.id}"
        ],
        "\n\n"
      )

    query =
      URI.encode_query(
        %{subject: dgettext("eyra-support", "recovery.subject"), body: body},
        :rfc3986
      )

    "mailto:#{@support_email}?#{query}"
  end

  def get_icon({%{group: group}, _} = _work_item) when is_binary(group) do
    String.downcase(group)
  end

  def get_icon(_), do: nil

  def singleton?(%{assigns: %{work_items: work_items}}) do
    length(work_items) == 1
  end

  @doc """
  Get participant from panel_info (external panel) or crew member's public_id.

  Looks for panel_info in multiple locations:
  1. Directly in assigns[:panel_info]
  2. In the live_context.data[:panel_info]
  """
  def get_participant(crew, user, assigns) do
    panel_info =
      assigns[:panel_info] ||
        get_in(assigns, [:live_context, Access.key(:data, %{}), :panel_info])

    case panel_info[:participant] do
      nil ->
        case Crew.Public.member(crew, user) do
          %{public_id: public_id} -> public_id
          nil -> nil
        end

      participant ->
        participant
    end
  end

  @doc """
  Builds work_items list from assignment for the given user.
  Each work_item is a tuple {workflow_item, task}.
  """
  def build_work_items(%{status: status, crew: crew} = assignment, user) do
    if Assignment.Public.tester?(assignment, user) or status == :online do
      member = Crew.Public.get_member(crew, user)
      build_member_work_items(assignment, member, user)
    else
      []
    end
  end

  @doc """
  The work items of `member`, as the page read them before it creates their tasks lazily.
  None when a task can't be created because the member is no longer active, as for someone
  who isn't a member: a panel import may deactivate them in between
  (`Crew.Public.create_member_task/4`).
  """
  def build_member_work_items(%{workflow: workflow} = assignment, %{} = member, user) do
    work_items =
      workflow
      |> Workflow.Model.ordered_items()
      |> Enum.map(&{&1, get_or_create_task(&1, assignment, member, user)})

    if Enum.any?(work_items, &match?({_item, nil}, &1)), do: [], else: work_items
  end

  def build_member_work_items(_assignment, nil, _user), do: []

  defp get_or_create_task(item, %{crew: crew} = assignment, member, user) do
    identifier = Assignment.Private.task_identifier(assignment, item, member)

    if task = Crew.Public.get_task(crew, identifier) do
      task
    else
      Crew.Public.create_member_task(crew, member, user, identifier)
    end
  end

  defmacro __using__(_opts) do
    quote do
      @behaviour Systems.Assignment.CrewTaskHelpers

      import Systems.Assignment.CrewTaskHelpers
      import Systems.Assignment.Html

      alias Systems.Assignment
      alias Systems.Crew
      alias Systems.Workflow

      import Frameworks.Pixel.Line

      # Consume :tool_completed event published by all ToolViews
      # (Feldspar, Manual, Instruction, Document, Graphite)
      def consume_event(%{name: :tool_completed}, socket) do
        {:stop, socket |> handle_tool_completed()}
      end

      def consume_event(%{name: :tool_initialized}, socket) do
        {:stop, socket |> handle_tool_initialized()}
      end

      def consume_event(
            %{name: :donate, payload: %{key: key, data: data}},
            %{assigns: %{work_item: {%{id: task, group: group}, _}}} = socket
          ) do
        {:continue,
         socket |> publish_event({:store, %{task: task, key: key, group: group, data: data}})}
      end

      # HTTP upload complete - blob stored, forward for delivery scheduling
      def consume_event(
            %{name: :blob_stored, payload: %{key: key, blob_id: blob_id}},
            %{assigns: %{work_item: {%{id: task, group: group}, _}}} = socket
          ) do
        {:stop,
         socket
         |> publish_event(
           {:deliver_blob, %{task: task, key: key, group: group, blob_id: blob_id}}
         )}
      end
    end
  end
end
