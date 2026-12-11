defmodule Systems.Assignment.Private do
  use MicaWeb, :verified_routes

  use Gettext, backend: MicaWeb.Gettext

  require Logger

  import Ecto.Query, only: [where: 3, select: 3]

  alias Mica.Repo
  alias Ecto.Multi
  alias Frameworks.Signal
  alias Frameworks.Utility.Identifier

  alias Systems.Account
  alias Systems.Account.User
  alias Systems.Affiliate
  alias Systems.Assignment
  alias Systems.Consent
  alias Systems.Workflow
  alias Systems.Crew
  alias Systems.Storage
  alias Systems.Monitor

  def ensure_affiliate!(%Assignment.Model{} = assignment) do
    {:ok, %{assignment: assignment}} = ensure_affiliate(assignment)
    assignment
  end

  def ensure_affiliate(%Assignment.Model{affiliate: nil} = assignment) do
    Multi.new()
    |> Multi.insert(:affiliate, Affiliate.Public.prepare_affiliate())
    |> Multi.update(:assignment, fn %{affiliate: affiliate} ->
      Assignment.Model.changeset(assignment, %{})
      |> Ecto.Changeset.put_assoc(:affiliate, affiliate)
    end)
    |> Signal.Public.multi_dispatch({:affiliate, :inserted})
    |> Repo.commit()
  end

  def ensure_affiliate(%Assignment.Model{} = assignment), do: {:ok, %{assignment: assignment}}

  def runtime_config(%Assignment.Model{special: nil}), do: %Assignment.RuntimeConfig{}

  def runtime_config(%Assignment.Model{} = assignment) do
    assignment
    |> get_template()
    |> Assignment.Template.runtime_config()
  end

  @doc """
  Which task view the participant gets: none without tasks, the single task
  view for one task, and for more the task list the template chose: the
  vertical `:list` or the `:horizontal_list`.
  """
  def task_view(%Assignment.Model{workflow: workflow} = assignment) do
    case workflow |> Workflow.Model.ordered_items() |> length() do
      0 -> :none
      1 -> :single
      _ -> task_list(assignment)
    end
  end

  defp task_list(assignment) do
    case runtime_config(assignment) do
      %{task_list: :horizontal} -> :horizontal_list
      _ -> :list
    end
  end

  @doc """
  Whether the participant sees the "Next, I am done" button. Only the vertical
  task list has it; the horizontal list finishes after its last task. The done
  screen shows Back exactly then, so the participant can undo the click.
  """
  def done_button?(%Assignment.Model{} = assignment, panel_info) do
    task_view(assignment) == :list and done_button_allowed?(assignment, panel_info)
  end

  defp done_button_allowed?(assignment, panel_info) do
    case runtime_config(assignment) do
      %{done_button_requires_redirect?: true} -> redirect_url?(panel_info)
      _ -> true
    end
  end

  defp redirect_url?(%{redirect_url: url}) when is_binary(url) and url != "", do: true
  defp redirect_url?(_), do: false

  def get_template(%Assignment.Model{special: special}), do: get_template(special)

  def get_template(:data_donation), do: %Assignment.TemplateDataDonation{id: :data_donation}

  def get_template(:benchmark_challenge),
    do: %Assignment.TemplateBenchmarkChallenge{id: :benchmark_challenge}

  def get_template(:paper_screening),
    do: %Assignment.TemplatePaperScreening{id: :paper_screening}

  def get_template(:questionnaire),
    do: %Assignment.TemplateQuestionnaire{id: :questionnaire}

  def get_template(special), do: Assignment.TemplateExtension.template!(special)

  @doc """
  The workflow library `user` gets in the CMS for `template`: the template's own, plus a
  block per survey host of `user`'s organisations when the template's Workflow tab opts in
  with `:survey_hosts` (`Systems.Alliance.Public.add_library_items/2`).
  """
  def workflow_config(template, user) do
    workflow_config = Assignment.Template.workflow_config(template)

    if survey_hosts?(template) do
      Systems.Alliance.Public.add_library_items(workflow_config, user)
    else
      workflow_config
    end
  end

  defp survey_hosts?(template) do
    case Assignment.Template.tabs(template)[:workflow] do
      {_title, %Assignment.Template.Flags.Workflow{survey_hosts: true}} -> true
      _ -> false
    end
  end

  @doc """
  True when the participant has to give consent and hasn't. Nobody has to consent
  again: a signature on any revision counts. Whoever joined while consent was off
  is never asked.
  """
  def no_consent?(%Assignment.Model{consent_agreement: consent_agreement} = assignment, user_ref) do
    Assignment.Model.consent_on?(assignment) and
      joined_while_consent_on?(assignment, user_ref) and
      not consent?(consent_agreement, user_ref)
  end

  defp consent?(consent_agreement, user_ref) do
    consent_agreement
    |> Consent.Queries.signature_query()
    |> where([signature: s], s.user_id == ^user_ref)
    |> Repo.exists?()
  end

  # Joining is the first time the participant entered the crew: coming back
  # after an expiry (such as declining consent) resets the same membership.
  defp joined_while_consent_on?(%Assignment.Model{crew_id: crew_id} = assignment, user_ref) do
    case joined_at(crew_id, user_ref) do
      nil ->
        true

      joined_at ->
        assignment
        |> Assignment.Model.consent_periods()
        |> Enum.any?(&Assignment.ConsentPeriodModel.during?(&1, joined_at))
    end
  end

  defp joined_at(crew_id, user_ref) do
    Crew.MemberModel
    |> where([m], m.crew_id == ^crew_id and m.user_id == ^user_ref)
    |> select([m], m.inserted_at)
    |> Repo.one()
  end

  def queue_progress_event(
        %Assignment.Model{} = assignment,
        event,
        %{user_id: user_id} = _crew_member
      ) do
    user = Account.Public.get_user!(user_id)
    Affiliate.Public.queue_event(assignment, %{progress: event}, user)
  end

  def queue_progress_event(%Assignment.Model{} = assignment, %Crew.TaskModel{} = crew_task, event) do
    with {:ok, %{title: title, position: position}} <- get_workflow_item(crew_task) do
      %{user: user} = Assignment.Public.get_member_by_task(crew_task, [:user])

      Affiliate.Public.queue_event(
        assignment,
        %{task_nr: position + 1, task_slug: slugify(title), progress: event},
        user
      )
    end
  end

  def slugify(nil), do: "?"

  def slugify(title) do
    title |> Slug.slugify(separator: ?_)
  end

  def log_performance_event(
        %Assignment.Model{} = assignment,
        %Crew.TaskModel{} = crew_task,
        topic
      ) do
    with {:ok, workflow_item} <- get_workflow_item(crew_task),
         {:ok, user_ref} <- get_crew_member(crew_task),
         false <- Assignment.Public.tester?(assignment, user_ref) do
      log_performance_event(assignment, {workflow_item, topic, user_ref})
    end
  end

  def log_performance_event(%Assignment.Model{} = assignment, topic, user_ref) do
    if not Assignment.Public.tester?(assignment, user_ref) do
      log_performance_event(assignment, {assignment, topic, user_ref})
    end
  end

  def log_performance_event(%Assignment.Model{} = assignment, event) do
    Multi.new()
    |> Monitor.Public.multi_log(event)
    |> Signal.Public.multi_dispatch({:assignment, :monitor_event},
      message: %{
        assignment: assignment,
        monitor_event: event
      }
    )
    |> Repo.commit()
  end

  @doc """
  Whether the Monitor has the member's finished event for the assignment, which every
  `{:crew_member, :finished_tasks}` logs (testers excepted).
  """
  def finished_logged?(%Assignment.Model{} = assignment, user_ref) do
    Monitor.Public.exists?(Monitor.Public.event({assignment, :finished, user_ref}))
  end

  def clear_performance_event(%Assignment.Model{} = assignment, topic, user_ref) do
    Monitor.Public.event({assignment, topic, user_ref})
    |> Monitor.Public.clear()
  end

  def storage_endpoint_key(%Assignment.Model{id: id}) do
    "assignment=#{id}"
  end

  def reward_idempotence_key(%Assignment.ParticipationModel{
        assignment_id: assignment_id,
        user_id: user_id
      }),
      do: reward_idempotence_key(assignment_id, user_id)

  def reward_idempotence_key(%Assignment.Model{id: assignment_id}, %User{id: user_id}) do
    reward_idempotence_key(assignment_id, user_id)
  end

  def reward_idempotence_key(assignment_id, user_id)
      when is_integer(assignment_id) and is_integer(user_id) do
    "assignment=#{assignment_id},user=#{user_id}"
  end

  def get_preview_url(%Assignment.Model{} = assignment) do
    # Preview uses the same affiliate URL as participants with a default participant ID
    # The affiliate controller detects the logged-in user is a tester and handles accordingly
    Systems.Affiliate.Public.url_for_resource(assignment) <> "?p=preview"
  end

  def page_title_default(:assignment_information),
    do: dgettext("eyra-assignment", "intro.page.title")

  def page_title_default(:assignment_helpdesk),
    do: dgettext("eyra-assignment", "support.page.title")

  def page_body_default(:assignment_information), do: ""
  def page_body_default(:assignment_helpdesk), do: ""

  def allowed_external_panel_ids() do
    Keyword.get(config(), :external_panels, [])
  end

  defp config() do
    Mica.Env.get(:assignment)
  end

  def connector_popup_module(:storage), do: Assignment.ConnectorPopupStorage
  def connector_popup_module(:panel), do: Assignment.ConnectorPopupPanel

  def connection_view_module(:storage), do: Assignment.ConnectionViewStorage
  def connection_view_module(:panel), do: Assignment.ConnectionViewPanel

  def connection_title(:storage, %{storage_endpoint: storage_endpoint}),
    do: connection_title(:storage, Storage.EndpointModel.special_field(storage_endpoint))

  def connection_title(:storage, storage_service_id),
    do: Storage.ServiceIds.translate(storage_service_id)

  def connection_title(:panel, %{external_panel: external_panel}),
    do: Assignment.ExternalPanelIds.translate(external_panel)

  # Crew Task & Workflow Item mapping

  @doc """
  The workflow item of a crew task. Returns `{:error, :not_found}` when the item
  has been deleted, which leaves its tasks orphaned.
  """
  def get_workflow_item(%Crew.TaskModel{} = task, preload \\ []) do
    with item_id when not is_nil(item_id) <- workflow_item_id(task),
         %Workflow.ItemModel{} = item <-
           Workflow.Public.get_item(String.to_integer(item_id), preload) do
      {:ok, item}
    else
      nil -> {:error, :not_found}
    end
  end

  def get_crew_member(%Crew.TaskModel{} = task, preload \\ []) do
    if member_id = member_id(task) do
      {:ok,
       member_id
       |> String.to_integer()
       |> Crew.Public.get_member!(preload)}
    else
      {:error, nil}
    end
  end

  def member_id(%Crew.TaskModel{identifier: identifier}),
    do: Identifier.get_attribute(identifier, "member")

  def workflow_item_id(%Crew.TaskModel{identifier: identifier}),
    do: Identifier.get_attribute(identifier, "item")

  def task_template(%Assignment.Model{}, %Workflow.ItemModel{id: item_id}) do
    ["item=#{item_id}"]
  end

  def task_identifier(
        assignment,
        workflow_item,
        %Crew.MemberModel{id: member_id}
      ) do
    task_identifier(assignment, workflow_item, member_id)
  end

  def task_identifier(%{special: _special}, %Workflow.ItemModel{id: item_id}, member_id) do
    ["item=#{item_id}", "member=#{member_id}"]
  end
end
