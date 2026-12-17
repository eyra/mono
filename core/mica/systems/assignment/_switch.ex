defmodule Systems.Assignment.Switch do
  use Frameworks.Signal.Handler

  use Mica, :auth

  alias Frameworks.Signal

  alias Systems.Project
  alias Systems.Account
  alias Systems.Assignment
  alias Systems.Notify
  alias Systems.Workflow
  alias Systems.Crew
  alias Systems.NextAction

  @assignment_accepted_event :assignment_accepted
  @assignment_declined_event :assignment_declined
  @assignment_started_event :assignment_started
  @assignment_finished_event :assignment_finished

  @task_started_event :task_started
  @task_finished_event :task_finished

  # A condition of the license check changed for `user`: their open study
  # pages run it again (UC-LINK-03 A2).
  @impl true
  def intercept({:license, :check_changed}, %{user: user, from_pid: from_pid}) do
    user
    |> Project.Public.list_owned_items(:assignment, Assignment.Model.preload_graph(:down))
    |> Enum.each(&update_content_page(&1, from_pid, user))

    :ok
  end

  @impl true
  def intercept({:affiliate, _} = signal, %{affiliate: affiliate} = message) do
    if assignment = Assignment.Public.get_by(affiliate, Assignment.Model.preload_graph(:down)) do
      dispatch!(
        {:assignment, signal},
        Map.merge(message, %{assignment: assignment})
      )
    end

    :ok
  end

  @impl true
  def intercept(
        {:assignment_participation, :obtained} = _signal,
        %{assignment_participation: participation, user: user, from_pid: from_pid} = _message
      ) do
    assignment =
      Assignment.Public.get!(participation.assignment_id, Assignment.Model.preload_graph(:down))

    update_content_page(assignment, from_pid)
    # update only the page for the user that changed
    update_crew_page(assignment, from_pid, user)
    update_assignment_embedded_views(assignment, from_pid)

    :ok
  end

  # Contribution submitted — the reward flip already happened inside the
  # Multi that fired this signal (see Assignment.Public.complete_participation).
  # We only do the post-commit housekeeping here: create the owner's
  # next-action and refresh the affected views.
  @impl true
  def intercept(
        {:assignment_participation, :completed} = _signal,
        %{assignment_participation: participation, from_pid: from_pid} = _message
      ) do
    assignment =
      Assignment.Public.get!(participation.assignment_id, Assignment.Model.preload_graph(:down))

    if Assignment.Public.funded?(assignment) do
      create_pending_contributions_next_action(assignment)
    end

    update_content_page(assignment, from_pid)
    update_assignment_embedded_views(assignment, from_pid)

    :ok
  end

  # Contribution accepted — reward already approved inside the Multi. Clear
  # the owner's next-action if this was the last one and refresh views.
  @impl true
  def intercept(
        {:assignment_participation, :accepted} = _signal,
        %{assignment_participation: participation, from_pid: from_pid} = _message
      ) do
    assignment =
      Assignment.Public.get!(participation.assignment_id, Assignment.Model.preload_graph(:down))

    if assignment.fund do
      dispatch!({:fund_rewards_summary, :updated}, %{user_id: participation.user_id})
    end

    notify_participant(:contribution_accepted, %{participation | assignment: assignment})

    update_content_page(assignment, from_pid)
    update_assignment_embedded_views(assignment, from_pid)

    :ok
  end

  # Contribution rejected — reward already rejected inside the Multi. Same
  # housekeeping as :accepted.
  @impl true
  def intercept(
        {:assignment_participation, :rejected} = _signal,
        %{assignment_participation: participation, from_pid: from_pid} = _message
      ) do
    assignment =
      Assignment.Public.get!(participation.assignment_id, Assignment.Model.preload_graph(:down))

    if assignment.fund do
      dispatch!({:fund_rewards_summary, :updated}, %{user_id: participation.user_id})
    end

    Assignment.Public.expire_member(assignment, participation.user_id)

    notify_participant(:contribution_declined, %{participation | assignment: assignment})

    update_content_page(assignment, from_pid)
    update_assignment_embedded_views(assignment, from_pid)

    :ok
  end

  @impl true
  def intercept(
        {:content_page, _} = signal,
        %{content_page: content_page} = message
      ) do
    if assignment =
         Assignment.Public.get_by_content_page(
           content_page,
           Assignment.Model.preload_graph(:down)
         ) do
      dispatch!(
        {:assignment, signal},
        Map.merge(message, %{assignment: assignment})
      )
    end

    :ok
  end

  @impl true
  def intercept(
        {:project_item, :inserted} = signal,
        %{project_item: %{advert: %{assignment_id: assignment_id}}} = message
      ) do
    assignment = Assignment.Public.get!(assignment_id, Assignment.Model.preload_graph(:down))

    handle(
      {:assignment, signal},
      Map.merge(message, %{assignment: assignment})
    )

    :ok
  end

  @impl true
  def intercept(
        {:project_item, :inserted} = signal,
        %{project_item: %{storage_endpoint: _} = project_item} = message
      ) do
    project_item
    |> Project.Public.get_node_by_item!()
    |> Project.Public.list_items(:assignment, Project.ItemModel.preload_graph(:down))
    |> Enum.map(& &1.assignment)
    |> Enum.each(fn assignment ->
      handle(
        {:assignment, signal},
        Map.merge(message, %{assignment: assignment})
      )
    end)

    :ok
  end

  @impl true
  def intercept(
        {:workflow, event} = _signal,
        %{workflow: workflow, from_pid: from_pid} = message
      ) do
    if assignment = Assignment.Public.get_by(workflow, Assignment.Model.preload_graph(:down)) do
      with {:workflow_item, :deleted} <- event do
        expire_crew_tasks(assignment, message)
      end

      case event do
        {:workflow_item, {:manual_tool, {:manual, {:manual_chapter, {:userflow_step, :visited}}}}} ->
          update_content_page(assignment, from_pid)

        {:workflow_item,
         {:manual_tool, {:manual, {:manual_chapter, {:manual_page, {:userflow_step, :visited}}}}}} ->
          update_content_page(assignment, from_pid)

        _ ->
          update_content_page(assignment, from_pid)
          # Only update the crew page if event is not related to userflow tracking
          update_crew_page(assignment, from_pid)
          update_assignment_embedded_views(assignment, from_pid)
          # Update crew task views when workflow changes (items added/removed/reordered)
          update_crew_task_views(assignment, from_pid)
      end
    end

    :ok
  end

  @impl true
  def intercept(
        {:crew, event} = _signal,
        %{crew: crew, crew_member: crew_member, from_pid: from_pid} = _message
      ) do
    if assignment = Assignment.Public.get_by(crew, Assignment.Model.preload_graph(:down)) do
      case event do
        {:crew_member, :accepted} ->
          Assignment.Private.log_performance_event(assignment, :accepted, crew_member)

          Assignment.Private.queue_progress_event(
            assignment,
            @assignment_accepted_event,
            crew_member
          )

        {:crew_member, :expired} ->
          # Keep the historical :declined metric key; changing it would split existing reporting.
          Assignment.Private.log_performance_event(assignment, :declined, crew_member)

          Assignment.Private.queue_progress_event(
            assignment,
            @assignment_declined_event,
            crew_member
          )

        {:crew_member, :started} ->
          Assignment.Private.log_performance_event(assignment, :started, crew_member)

          Assignment.Private.queue_progress_event(
            assignment,
            @assignment_started_event,
            crew_member
          )

        {:crew_member, :finished_tasks} ->
          Assignment.Private.log_performance_event(assignment, :finished, crew_member)

          Assignment.Private.queue_progress_event(
            assignment,
            @assignment_finished_event,
            crew_member
          )
      end

      update_content_page(assignment, from_pid)
      # update only the page for the crew_member that changed
      update_crew_page(assignment, from_pid, crew_member)
      update_assignment_embedded_views(assignment, from_pid)
    end

    :ok
  end

  @impl true
  def intercept({:assignment_info, _} = signal, %{assignment_info: info} = message) do
    if assignment = Assignment.Public.get_by(info, Assignment.Model.preload_graph(:down)) do
      dispatch!(
        {:assignment, signal},
        Map.merge(message, %{assignment: assignment})
      )
    end

    :ok
  end

  @impl true
  def intercept({:assignment_page_ref, _} = signal, %{assignment_page_ref: page_ref} = message) do
    assignment = Assignment.Public.get_by(page_ref, Assignment.Model.preload_graph(:down))

    dispatch!(
      {:assignment, signal},
      Map.merge(message, %{assignment: assignment})
    )

    :ok
  end

  @impl true
  def intercept({:assignment, _} = signal, message) do
    handle(signal, message)
    :ok
  end

  def intercept(
        {:consent_agreement, {:consent_signature, :created}} = _signal,
        %{
          consent_agreement: consent_agreement,
          consent_signature: %{user: user},
          from_pid: from_pid
        } = _message
      ) do
    if assignment =
         Assignment.Public.get_by(consent_agreement, Assignment.Model.preload_graph(:down)) do
      Assignment.Private.clear_performance_event(assignment, :declined, user)
      Assignment.Public.reset_member(assignment, user, dispatch: false)

      update_content_page(assignment, from_pid)
      # update only the page for the user that accepted the consent
      update_crew_page(assignment, from_pid, user.id)
      update_assignment_embedded_views(assignment, from_pid)
    end

    :ok
  end

  def intercept(
        {:crew_task, event} = _signal,
        %{crew_task: %{crew_id: crew_id} = crew_task, from_pid: from_pid} = message
      ) do
    Assignment.Public.list_by_crew(crew_id, Assignment.Model.preload_graph(:down))
    |> Enum.each(fn assignment ->
      case event do
        :started ->
          Assignment.Private.log_performance_event(assignment, crew_task, :started)
          Assignment.Private.queue_progress_event(assignment, crew_task, @task_started_event)

        :completed ->
          Assignment.Private.log_performance_event(assignment, crew_task, :finished)
          Assignment.Private.queue_progress_event(assignment, crew_task, @task_finished_event)

          finish_member_if_required_tasks_finished(assignment, crew_task, message)

        :unavailable ->
          {:ok, _} = Assignment.Public.release_member_after_unavailable(assignment, crew_task)

        _ ->
          :ok
      end

      update_crew_task_next_action(assignment, message)

      update_content_page(assignment, from_pid)
      # update only the page for the crew_member that is the owner of the crew_task
      update_crew_page(assignment, from_pid, crew_task)
      update_assignment_embedded_views(assignment, from_pid)
      # Update embedded task views
      update_crew_task_views(assignment, from_pid)
    end)

    :ok
  end

  @impl true
  def intercept(
        {:project_node, :delete_item} = _signal,
        %{project_item: %{assignment_id: assignment_id}} = _message
      )
      when not is_nil(assignment_id) do
    assignment = Assignment.Public.get!(assignment_id)
    Assignment.Public.update!(assignment, %{status: :idle})
    :ok
  end

  def intercept({:lab_tool, :reservations_cancelled}, %{tool: tool, user: user}) do
    # reset the membership (with new expiration time), so user has time to reserve a spot on a different time slot
    if assignment = Assignment.Public.get_by_tool(tool, [:crew]) do
      Assignment.Public.reset_member(assignment, user, dispatch: true)
    end

    :ok
  end

  def intercept({:lab_tool, :reservation_created}, %{tool: tool, user: user}) do
    if Assignment.Public.get_by_tool(tool) do
      Assignment.Public.start_task(tool, user)
    end

    :ok
  end

  def intercept({:zircon_screening_tool, _} = signal, %{zircon_screening_tool: tool} = message) do
    if assignment = Assignment.Public.get_by_tool(tool, Assignment.Model.preload_graph(:down)) do
      dispatch!(
        {:assignment, signal},
        Map.merge(message, %{assignment: assignment})
      )
    end

    :ok
  end

  defp handle(
         {:assignment, :monitor_event},
         %{assignment: %{id: assignment_id}, from_pid: from_pid} = _message
       ) do
    assignment = reload_for_views(assignment_id)
    # Don't update the crew page here
    update_content_page(assignment, from_pid)
  end

  defp handle(
         {:assignment, _},
         %{assignment: %{id: assignment_id}, from_pid: from_pid} = _message
       ) do
    assignment = reload_for_views(assignment_id)
    update_content_page(assignment, from_pid)
    update_crew_page(assignment, from_pid)
    update_assignment_embedded_views(assignment, from_pid)
  end

  # Callers of {:assignment, _} may dispatch a bare model (e.g.
  # Advert.Public.handle_exclusion), but the view builders need the full graph.
  defp reload_for_views(assignment_id) do
    Assignment.Public.get!(assignment_id, Assignment.Model.preload_graph(:down))
  end

  defp expire_crew_tasks(
         %Assignment.Model{crew: crew} = assignment,
         %{workflow_item: %Workflow.ItemModel{} = workflow_item}
       ) do
    task_template = Assignment.Private.task_template(assignment, workflow_item)
    Crew.Public.expire_tasks_by_template(crew, task_template)
  end

  defp update_content_page(model, from_pid) do
    dispatch!({:page, Assignment.ContentPage}, %{id: model.id, model: model, from_pid: from_pid})
  end

  # Only `user`'s page: the change is theirs alone.
  defp update_content_page(model, from_pid, %Account.User{id: user_id}) do
    dispatch!({:page, Assignment.ContentPage}, %{
      id: model.id,
      user_id: user_id,
      model: model,
      from_pid: from_pid
    })
  end

  defp update_crew_page(model, from_pid, %Crew.TaskModel{} = crew_task) do
    crew_member = Assignment.Public.get_member_by_task(crew_task)
    update_crew_page(model, from_pid, crew_member)
  end

  defp update_crew_page(model, from_pid, %Crew.MemberModel{user_id: user_id}) do
    update_crew_page(model, from_pid, user_id)
  end

  defp update_crew_page(model, from_pid, %Account.User{id: user_id}) do
    update_crew_page(model, from_pid, user_id)
  end

  defp update_crew_page(model, from_pid, user_id) when is_integer(user_id) do
    dispatch!({:page, Assignment.CrewPage}, %{
      id: model.id,
      user_id: user_id,
      model: model,
      from_pid: from_pid
    })
  end

  defp update_crew_page(model, from_pid) do
    dispatch!({:page, Assignment.CrewPage}, %{id: model.id, model: model, from_pid: from_pid})
  end

  defp update_crew_task_views(assignment, from_pid) do
    dispatch!({:embedded_live_view, Assignment.CrewTaskSingleView}, %{
      id: assignment.id,
      model: assignment,
      from_pid: from_pid
    })

    dispatch!({:embedded_live_view, Assignment.CrewTaskListView}, %{
      id: assignment.id,
      model: assignment,
      from_pid: from_pid
    })

    dispatch!({:embedded_live_view, Assignment.CrewTaskHorizontalListView}, %{
      id: assignment.id,
      model: assignment,
      from_pid: from_pid
    })
  end

  defp update_assignment_embedded_views(assignment, from_pid) do
    dispatch!({:embedded_live_view, Assignment.OnboardingView}, %{
      id: assignment.id,
      model: assignment,
      from_pid: from_pid
    })

    dispatch!({:embedded_live_view, Assignment.OnboardingConsentView}, %{
      id: assignment.id,
      model: assignment,
      from_pid: from_pid
    })

    dispatch!({:embedded_live_view, Assignment.CrewWorkView}, %{
      id: assignment.id,
      model: assignment,
      from_pid: from_pid
    })

    dispatch!({:embedded_live_view, Assignment.FinishedView}, %{
      id: assignment.id,
      model: assignment,
      from_pid: from_pid
    })

    dispatch!({:embedded_live_view, Assignment.ContributionsView}, %{
      id: assignment.id,
      model: assignment,
      from_pid: from_pid
    })
  end

  defp update_crew_task_next_action(%{id: assignment_id}, %{
         changeset: %{
           data: %{status: old_status, auth_node_id: auth_node_id},
           changes: %{status: new_status}
         }
       }) do
    users = auth_module().users_with_role(auth_node_id, :owner)

    opts = [
      key: "#{assignment_id}",
      params: %{
        "id" => assignment_id,
        "node_id" => Systems.Project.Public.get_node_id_by(assignment_id)
      }
    ]

    case {old_status, new_status} do
      {_, :rejected} ->
        NextAction.Public.create_next_action(users, Assignment.CheckRejection, opts)

      {:rejected, _} ->
        NextAction.Public.clear_next_action(users, Assignment.CheckRejection, opts)

      _ ->
        nil
    end
  end

  defp update_crew_task_next_action(_, _), do: nil

  # Only the completion that finishes the member's required tasks completes the participation
  # and sends {:crew_member, :finished_tasks}: not a task that doesn't count (such as an
  # optional manual) nor a task that was already finished.
  defp finish_member_if_required_tasks_finished(assignment, crew_task, message) do
    Assignment.Public.finish_if_required_tasks_finished_by(
      assignment,
      task_before(crew_task, message)
    )
  end

  # A task completed again is dispatched without a changeset.
  defp task_before(_crew_task, %{changeset: %{data: %Crew.TaskModel{} = task}}), do: task
  defp task_before(crew_task, _message), do: crew_task

  defp notify_participant(
         type,
         %Assignment.ParticipationModel{
           id: participation_id,
           user_id: user_id,
           rejected_message: rejected_message,
           assignment: %Assignment.Model{id: assignment_id, info: info} = assignment
         }
       ) do
    Notify.Public.record_event(%Notify.EventAttrs{
      type: type,
      subject_user: %{id: user_id},
      metadata: %{
        "assignment_id" => assignment_id,
        "assignment_title" => info && info.title,
        "node_id" => Systems.Project.Public.get_node_id_by(assignment),
        "rejected_message" => rejected_message
      },
      correlation_id: "participation:#{participation_id}",
      source: __MODULE__
    })
  end

  defp create_pending_contributions_next_action(%Assignment.Model{id: assignment_id} = assignment) do
    case Assignment.Public.owners(assignment) do
      [] ->
        :ok

      owners ->
        NextAction.Public.create_next_action(
          owners,
          Systems.Assignment.NextActions.PendingContributions,
          key: "#{assignment_id}",
          params: %{
            "assignment_id" => assignment_id,
            "node_id" => Systems.Project.Public.get_node_id_by(assignment)
          }
        )
    end
  end
end
