defmodule Systems.Assignment.Public do
  @moduledoc """
  The assignment context.
  """
  use Mica, :public
  import Ecto.Query, warn: false
  import Systems.Assignment.Queries
  import Systems.Assignment.Private, only: [reward_idempotence_key: 1, reward_idempotence_key: 2]

  require Logger

  alias Ecto.Multi
  alias Mica.Repo
  alias MicaWeb.UI.Timestamp
  alias Systems.Account.User
  alias Frameworks.Utility.EctoHelper
  alias Frameworks.Concept
  alias Frameworks.Signal

  alias Systems.Affiliate
  alias Systems.Alliance
  alias Systems.Assignment
  alias Systems.Account
  alias Systems.Content
  alias Systems.Consent
  alias Systems.Fund
  alias Systems.Workflow
  alias Systems.Crew
  alias Systems.Storage

  @min_expiration_timeout 30

  def get!(id, preload \\ []) do
    from(a in Assignment.Model, preload: ^preload)
    |> Repo.get!(id)
  end

  def get(id, preload \\ []) do
    from(a in Assignment.Model, preload: ^preload)
    |> Repo.get(id)
  end

  def get_by_content_page(%Content.PageModel{} = page, preload \\ []) do
    assignment_query(page)
    |> Repo.one()
    |> Repo.preload(preload)
  end

  @doc """
  A "funded" assignment has a fund AND at least one pay-in on that fund.
  The fund alone doesn't qualify — every assignment gets an empty fund
  at assembly time (`_assembly.ex`), so fund-existence is not a signal
  that money is actually involved.
  """
  def funded?(%Assignment.Model{fund: %Fund.Model{} = fund}), do: Fund.Public.has_pay_ins?(fund)
  def funded?(%Assignment.Model{}), do: false

  def get_workflow!(id, preload \\ []) do
    from(a in Workflow.Model, preload: ^preload)
    |> Repo.get!(id)
  end

  def list_by_crew(crew, preload \\ [])

  def list_by_crew(%{id: crew_id}, preload), do: list_by_crew(crew_id, preload)

  def list_by_crew(crew_id, preload) when is_number(crew_id) do
    from(a in Assignment.Model, where: a.crew_id == ^crew_id, preload: ^preload)
    |> Repo.all()
  end

  # A participant who is also a tester of the crew has two role rows: one assignment.
  def list_by_participant(%Account.User{} = user, preload \\ []) do
    assignment_query(user, :participant)
    |> distinct(true)
    |> Repo.all()
    |> Repo.preload(preload)
  end

  def get_by(association, preload \\ [])

  def get_by(%Affiliate.Model{id: id}, preload), do: get_by(:affiliate_id, id, preload)

  def get_by(%Assignment.PageRefModel{assignment_id: id}, preload), do: get!(id, preload)

  def get_by(%Assignment.InfoModel{id: id}, preload), do: get_by(:info_id, id, preload)

  def get_by(%Storage.EndpointModel{id: id}, preload),
    do: get_by(:storage_endpoint_id, id, preload)

  def get_by(%Consent.AgreementModel{id: id}, preload),
    do: get_by(:consent_agreement_id, id, preload)

  def get_by(%Workflow.Model{id: id}, preload), do: get_by(:workflow_id, id, preload)

  def get_by(%Crew.Model{id: id}, preload), do: get_by(:crew_id, id, preload)

  def get_by(field_name, id, preload) when is_atom(field_name) do
    Repo.get_by(Assignment.Model, [{field_name, id}])
    |> Repo.preload(preload)
  end

  def get_by_workflow_item_id(workflow_item_id, preload \\ []) do
    case Workflow.Public.get_item(String.to_integer(workflow_item_id)) do
      %{workflow_id: workflow_id} -> Assignment.Public.get_by(:workflow_id, workflow_id, preload)
      nil -> nil
    end
  end

  def get_by_tool_ref(workflow, preload \\ [])

  def get_by_tool_ref(%Workflow.ToolRefModel{id: id}, preload), do: get_by_tool_ref(id, preload)

  def get_by_tool_ref(tool_ref_id, preload) do
    query_by_tool_ref(tool_ref_id, preload)
    |> Repo.one()
  end

  def get_by_tool(tool, preload \\ [])

  def get_by_tool(%{id: id} = tool, preload) do
    field_name = Workflow.ToolRefModel.tool_id_field(tool)

    query_by_tool(field_name, id, preload)
    |> Repo.one()
  end

  @doc """
  The task of `user` for the workflow item of `tool`, in the tool's assignment; nil when
  the user isn't a member there or the item has no task for them.
  """
  def participant_task(%{id: _id} = tool, %User{} = user) do
    with %Assignment.Model{crew: crew} = assignment <- get_by_tool(tool, [:crew]),
         %{tool_ref: %{workflow_item: %Workflow.ItemModel{} = item}} <-
           Repo.preload(tool, tool_ref: :workflow_item),
         %Crew.MemberModel{} = member <- Crew.Public.get_member(crew, user) do
      Crew.Public.get_task(crew, Assignment.Private.task_identifier(assignment, item, member))
    else
      _ -> nil
    end
  end

  def query_by_tool(field_name, id, preload) do
    from(assignment in Assignment.Model,
      join: workflow in Workflow.Model,
      on: workflow.id == assignment.workflow_id,
      join: workflow_item in Workflow.ItemModel,
      on: workflow_item.workflow_id == workflow.id,
      join: tool_ref in Workflow.ToolRefModel,
      on: tool_ref.id == workflow_item.tool_ref_id,
      where: field(tool_ref, ^field_name) == ^id,
      preload: ^preload
    )
  end

  def query_by_tool_ref(tool_ref_id, preload) do
    from(assignment in Assignment.Model,
      join: workflow in Workflow.Model,
      on: workflow.id == assignment.workflow_id,
      join: workflow_item in Workflow.ItemModel,
      on: workflow_item.workflow_id == workflow.id,
      join: tool_ref in Workflow.ToolRefModel,
      on: tool_ref.id == ^tool_ref_id,
      preload: ^preload
    )
  end

  def obtain_participation!(%Assignment.Model{} = assignment, %Account.User{} = user) do
    {:ok, participation} = obtain_participation(assignment, user)
    participation
  end

  def obtain_participation(%Assignment.Model{} = assignment, %Account.User{} = user) do
    Multi.new()
    |> Multi.insert(
      :assignment_participation,
      prepare_participation(assignment, user),
      on_conflict: {:replace, [:updated_at]},
      conflict_target: [:assignment_id, :user_id]
    )
    |> Signal.Public.multi_dispatch({:assignment_participation, :obtained},
      message: %{user: user}
    )
    |> Repo.commit()
    |> case do
      {:ok, %{assignment_participation: participation}} ->
        {:ok, participation}

      error ->
        error
    end
  end

  def get_participation(%Assignment.Model{} = assignment, %User{} = user) do
    from(p in Assignment.ParticipationModel,
      where: p.assignment_id == ^assignment.id,
      where: p.user_id == ^user.id
    )
    |> Repo.one()
  end

  def list_participations(%Assignment.Model{} = assignment, preload \\ []) do
    from(p in Assignment.ParticipationModel,
      where: p.assignment_id == ^assignment.id,
      order_by: [asc: p.id]
    )
    |> Repo.all()
    |> Repo.preload(preload)
  end

  @doc """
  Participations that have been submitted but not yet reviewed — the
  "pending" section of the Contributions tab. Ordered oldest-first so the
  reviewer works through them FIFO.
  """
  def list_pending_participations(%Assignment.Model{} = assignment, preload \\ []) do
    from(p in Assignment.ParticipationModel,
      where:
        p.assignment_id == ^assignment.id and not is_nil(p.completed_at) and
          is_nil(p.accepted_at) and is_nil(p.rejected_at),
      order_by: [asc: p.completed_at, asc: p.id]
    )
    |> Repo.all()
    |> Repo.preload(preload)
  end

  @doc """
  Participations that have been accepted by the owner — the "confirmed"
  section. Most-recently-accepted first.
  """
  def list_accepted_participations(%Assignment.Model{} = assignment, preload \\ []) do
    from(p in Assignment.ParticipationModel,
      where: p.assignment_id == ^assignment.id and not is_nil(p.accepted_at),
      order_by: [desc: p.accepted_at, desc: p.id]
    )
    |> Repo.all()
    |> Repo.preload(preload)
  end

  @doc """
  Participations that have been rejected by the owner — the "declined"
  section. Most-recently-rejected first.
  """
  def list_rejected_participations(%Assignment.Model{} = assignment, preload \\ []) do
    from(p in Assignment.ParticipationModel,
      where: p.assignment_id == ^assignment.id and not is_nil(p.rejected_at),
      order_by: [desc: p.rejected_at, desc: p.id]
    )
    |> Repo.all()
    |> Repo.preload(preload)
  end

  def list_user_ids(assignment_ids) when is_list(assignment_ids) do
    from(u in User,
      join: m in Crew.MemberModel,
      on: m.user_id == u.id,
      join: a in Assignment.Model,
      on: a.crew_id == m.crew_id,
      where: a.id in ^assignment_ids,
      select: u.id
    )
    |> Repo.all()
  end

  def prepare(
        %{} = attrs,
        crew,
        info,
        affiliate,
        page_refs,
        workflow,
        fund,
        consent_agreement,
        auth_node
      ) do
    %Assignment.Model{}
    |> Assignment.Model.changeset(attrs)
    |> Ecto.Changeset.put_assoc(:info, info)
    |> Ecto.Changeset.put_assoc(:affiliate, affiliate)
    |> Ecto.Changeset.put_assoc(:page_refs, page_refs)
    |> Ecto.Changeset.put_assoc(:workflow, workflow)
    |> Ecto.Changeset.put_assoc(:crew, crew)
    |> Ecto.Changeset.put_assoc(:fund, fund)
    |> Ecto.Changeset.put_assoc(:consent_agreement, consent_agreement)
    |> Ecto.Changeset.put_assoc(:auth_node, auth_node)
  end

  def prepare_participation(%Assignment.Model{} = assignment, %User{} = user) do
    %Assignment.ParticipationModel{}
    |> Assignment.ParticipationModel.changeset(%{})
    |> Ecto.Changeset.put_assoc(:assignment, assignment)
    |> Ecto.Changeset.put_assoc(:user, user)
  end

  def prepare_info(%{} = attrs) do
    %Assignment.InfoModel{}
    |> Assignment.InfoModel.changeset(:create, attrs)
  end

  def prepare_workflow(special, [_ | _] = items, auth_node) do
    %Workflow.Model{}
    |> Workflow.Model.changeset(%{special: special})
    |> Ecto.Changeset.put_assoc(:auth_node, auth_node)
    |> Ecto.Changeset.put_assoc(:items, items)
  end

  def prepare_workflow(special, _, auth_node) do
    %Workflow.Model{}
    |> Workflow.Model.changeset(%{special: special})
    |> Ecto.Changeset.put_assoc(:auth_node, auth_node)
  end

  def prepare_workflow_items(tool_refs) when is_list(tool_refs) do
    tool_refs
    |> Enum.with_index()
    |> Enum.map(fn {tool_ref, index} -> prepare_workflow_item(tool_ref, %{position: index}) end)
  end

  def prepare_workflow_item(tool_ref, attrs \\ %{}) do
    %Workflow.ItemModel{}
    |> Workflow.ItemModel.changeset(attrs)
    |> Ecto.Changeset.put_assoc(:tool_ref, tool_ref)
  end

  def prepare_tool_ref(special, tool) do
    field_name = Workflow.ToolRefModel.tool_field(tool)
    Workflow.Public.prepare_tool_ref(special, field_name, tool)
  end

  def prepare_page_refs(_template, auth_node) do
    [
      prepare_page_ref(auth_node, :assignment_information)
    ]
  end

  def prepare_page_ref(auth_node, key) when is_atom(key) do
    page_body = Assignment.Private.page_body_default(key)
    page_auth_node = auth_module().prepare_node(auth_node)
    page = Content.Public.prepare_page(page_body, page_auth_node)

    %Assignment.PageRefModel{}
    |> Assignment.PageRefModel.changeset(%{key: key})
    |> Ecto.Changeset.put_assoc(:page, page)
  end

  def create_page_ref(%Assignment.Model{auth_node: auth_node} = assignment, key) do
    page_ref =
      prepare_page_ref(auth_node, key)
      |> Ecto.Changeset.put_assoc(:assignment, assignment)

    Multi.new()
    |> Multi.insert(:assignment_page_ref, page_ref)
    |> Signal.Public.multi_dispatch({:assignment_page_ref, :inserted})
    |> Repo.commit()
  end

  def delete_page_ref(
        %Assignment.PageRefModel{assignment_id: assignment_id, page_id: page_id} = page_ref
      ) do
    page_refs =
      from(pr in Assignment.PageRefModel,
        where: pr.assignment_id == ^assignment_id,
        where: pr.page_id == ^page_id
      )

    Multi.new()
    |> Multi.delete_all(:assignment_page_refs, page_refs)
    |> Signal.Public.multi_dispatch({:assignment_page_ref, :deleted},
      message: %{
        assignment_page_ref: page_ref
      }
    )
    |> Repo.commit()
  end

  def delete_storage_endpoint!(%{storage_endpoint_id: nil} = assignment) do
    assignment
  end

  def delete_storage_endpoint!(%{storage_endpoint: %Ecto.Association.NotLoaded{}} = assignment) do
    Repo.preload(assignment, :storage_endpoint, Storage.EndpointModel.preload_graph(:down))
    |> delete_storage_endpoint!()
  end

  def delete_storage_endpoint!(%{storage_endpoint: storage_endpoint} = assignment) do
    changeset =
      Assignment.Model.changeset(assignment, %{})
      |> Ecto.Changeset.put_assoc(:storage_endpoint, nil)

    storage_endpoint_special = Storage.EndpointModel.special(storage_endpoint)

    {:ok, %{assignment: assignment}} =
      Multi.new()
      |> EctoHelper.update_and_dispatch(changeset, :assignment)
      |> Multi.delete(:storage_endpoint_special, storage_endpoint_special)
      |> Repo.commit()

    assignment
  end

  @doc """
  Switches consent on. Reuses the assignment's agreement, so its texts and
  signatures come back; creates one when the assignment has none yet.
  """
  def enable_consent(%Assignment.Model{id: id}) do
    update_consent(id, &enable_consent_changeset/1)
  end

  @doc """
  Switches consent off. The agreement stays linked, with its texts and signatures.
  """
  def disable_consent(%Assignment.Model{id: id}) do
    update_consent(id, &disable_consent_changeset/1)
  end

  # Decides on the stored assignment, not on the caller's copy, so a switch from a
  # stale view that repeats the current state changes nothing.
  defp update_consent(id, changeset_fun) do
    Multi.new()
    |> Multi.run(:stored, fn repo, _ ->
      from(a in Assignment.Model, where: a.id == ^id, lock: "FOR NO KEY UPDATE")
      |> repo.one!()
      |> repo.preload([:consent_agreement, :auth_node])
      |> then(&{:ok, &1})
    end)
    |> Multi.run(:assignment, fn _repo, %{stored: assignment} ->
      save_consent(assignment, changeset_fun.(assignment))
    end)
    |> Repo.commit()
    |> case do
      {:ok, %{assignment: assignment}} -> {:ok, assignment}
      {:error, _operation, error, _changes} -> {:error, error}
    end
  end

  defp save_consent(assignment, nil), do: {:ok, assignment}
  defp save_consent(assignment, changeset), do: Mica.Persister.save(assignment, changeset)

  defp enable_consent_changeset(
         %Assignment.Model{consent_agreement_id: nil, auth_node: auth_node} = assignment
       ) do
    assignment
    |> Assignment.Model.changeset(%{})
    |> Ecto.Changeset.put_assoc(:consent_agreement, Consent.Public.prepare_agreement(auth_node))
    |> Ecto.Changeset.put_embed(:consent_periods, [])
  end

  defp enable_consent_changeset(%Assignment.Model{consent_periods: periods} = assignment) do
    if Assignment.Model.consent_on?(assignment) do
      nil
    else
      started = %Assignment.ConsentPeriodModel{started_at: Timestamp.naive_now()}
      put_consent_periods(assignment, periods ++ [started])
    end
  end

  defp disable_consent_changeset(%Assignment.Model{} = assignment) do
    if Assignment.Model.consent_on?(assignment) do
      now = Timestamp.naive_now()

      periods =
        assignment
        |> Assignment.Model.consent_periods()
        |> Enum.map(&%{&1 | ended_at: &1.ended_at || now})

      put_consent_periods(assignment, periods)
    end
  end

  defp put_consent_periods(assignment, periods) do
    periods =
      Enum.map(periods, fn %{started_at: started_at, ended_at: ended_at} ->
        %Assignment.ConsentPeriodModel{started_at: started_at, ended_at: ended_at}
      end)

    assignment
    |> Assignment.Model.changeset(%{})
    |> Ecto.Changeset.put_embed(:consent_periods, periods)
  end

  def copy(
        %Assignment.Model{} = assignment,
        %Assignment.InfoModel{} = info,
        %Workflow.Model{} = workflow,
        %Fund.Model{} = fund,
        auth_node
      ) do
    # don't copy crew, just create a new one
    crew = Crew.Public.prepare(auth_node)

    %Assignment.Model{}
    |> Assignment.Model.changeset(Map.from_struct(assignment))
    |> Ecto.Changeset.put_assoc(:info, info)
    |> Ecto.Changeset.put_assoc(:workflow, workflow)
    |> Ecto.Changeset.put_assoc(:fund, fund)
    |> Ecto.Changeset.put_assoc(:crew, crew)
    |> Ecto.Changeset.put_assoc(:auth_node, auth_node)
    |> Repo.insert!()
  end

  def copy_info(%Assignment.InfoModel{} = info) do
    %Assignment.InfoModel{}
    |> Assignment.InfoModel.changeset(:copy, Map.from_struct(info))
    |> Repo.insert!()
  end

  def copy_workflow(%Workflow.Model{} = workflow) do
    %Workflow.Model{}
    |> Workflow.Model.changeset(Map.from_struct(workflow))
    |> Repo.insert!()
  end

  def exclude(%Assignment.Model{} = assignment1, %Assignment.Model{} = assignment2) do
    Multi.new()
    |> Assignment.ExcludeModel.exclude(assignment1, assignment2)
    |> Assignment.ExcludeModel.exclude(assignment2, assignment1)
    |> Repo.commit()
  end

  def include(%Assignment.Model{} = assignment1, %Assignment.Model{} = assignment2) do
    Multi.new()
    |> Assignment.ExcludeModel.include(assignment1, assignment2)
    |> Assignment.ExcludeModel.include(assignment2, assignment1)
    |> Repo.commit()
  end

  def update(assignment, %{} = attrs) do
    changeset = Assignment.Model.changeset(assignment, attrs)
    Mica.Persister.save(assignment, changeset)
  end

  def update!(assignment, %{} = attrs) do
    case __MODULE__.update(assignment, attrs) do
      {:ok, assignment} -> assignment
      _ -> nil
    end
  end

  def update_fund(assignment, fund) do
    changeset =
      Assignment.Model.changeset(assignment, %{})
      |> Ecto.Changeset.put_assoc(:fund, fund)

    Mica.Persister.save(assignment, changeset)
  end

  def update_storage_endpoint(assignment, storage_endpoint) do
    changeset =
      Assignment.Model.changeset(assignment, %{})
      |> Ecto.Changeset.put_assoc(:storage_endpoint, storage_endpoint)

    Mica.Persister.save(assignment, changeset)
  end

  def add_participant!(%Assignment.Model{} = assignment, user) do
    assignment =
      Repo.preload(assignment, [
        :crew,
        :info,
        fund: [:available, :pending, :currency, :currency_ledger]
      ])

    {:ok, %{member: member}} =
      Crew.Public.apply_member_with_role(
        assignment.crew,
        user,
        :participant,
        nil,
        reset_opts(assignment)
      )

    reserve_reward!(assignment, user)
    clear_panel_deactivation(assignment, user)

    {:ok, %{member: member}}
  end

  defp reserve_reward!(
         %Assignment.Model{
           fund: %Fund.Model{} = fund,
           info: %{subject_reward: amount}
         } = assignment,
         %User{} = user
       )
       when is_integer(amount) and amount > 0 do
    reward_idempotence_key = reward_idempotence_key(assignment, user)

    if Fund.Public.reward_has_outstanding_deposit?(reward_idempotence_key) do
      :ok
    else
      case Fund.Public.create_reward(
             ensure_fund_currency(fund),
             amount,
             user,
             reward_idempotence_key
           ) do
        {:ok, _} ->
          :ok

        {:error, step, reason, _} ->
          Logger.error(
            "[Assignment] reserve_reward! failed at #{step}: #{inspect(reason)} " <>
              "assignment=#{assignment.id} user=#{user.id}"
          )

          # A participant must never join with money silently un-reserved.
          raise "reserve_reward! failed at #{step}: #{inspect(reason)} " <>
                  "(assignment=#{assignment.id} user=#{user.id})"
      end
    end
  end

  defp reserve_reward!(_assignment, _user), do: :ok

  # Pre-fix funds persisted only currency_ledger; resolve currency from it so
  # bookkeeping (which needs fund.currency) still works on those rows.
  defp ensure_fund_currency(%Fund.Model{currency: %Fund.CurrencyModel{}} = fund), do: fund

  defp ensure_fund_currency(%Fund.Model{currency_ledger: %{currency: ledger_currency}} = fund)
       when is_atom(ledger_currency) and not is_nil(ledger_currency) do
    %{fund | currency: Fund.Assembly.get_or_create(ledger_currency)}
  end

  defp ensure_fund_currency(fund), do: fund

  def participant_id(%Assignment.Model{crew: crew}, user) do
    case Crew.Public.get_member_including_expired(crew, user) do
      %{public_id: public_id} -> {:ok, public_id}
      _ -> :error
    end
  end

  @doc """
  The id a crew member is known by in the assignment's data, as in the participant
  export (`Assignment.Queries.participant_query/1`): their `sub` at the panel when its
  import enrolled them (`Assignment.PanelImport.member_sub/2`); else their identifier at
  the assignment's affiliate; else their crew member id. Returns `:error` when the user is
  not a member of the crew.
  """
  def participant_identifier(%Assignment.Model{} = assignment, user) do
    with {:ok, public_id} <- participant_id(assignment, user) do
      {:ok, data_identifier(assignment, user) || public_id}
    end
  end

  defp data_identifier(
         %Assignment.Model{affiliate: %Affiliate.Model{} = affiliate} = assignment,
         %User{id: user_id} = user
       ) do
    Assignment.PanelImport.member_sub(assignment, user_id) ||
      Affiliate.Public.get_identifier(affiliate, user)
  end

  # The deprecated external panel keeps the crew member id, as before
  defp data_identifier(%Assignment.Model{affiliate: nil, external_panel: nil} = assignment, %User{
         id: user_id
       }) do
    Assignment.PanelImport.member_sub(assignment, user_id)
  end

  defp data_identifier(_assignment, _user), do: nil

  # Only entities that carry an auth node: a Workflow.ItemModel has none, so it
  # has no tree to resolve an owner from.
  def owner!(%Assignment.Model{} = assignment), do: parent_owner!(assignment)
  def owner!(%Workflow.Model{} = workflow), do: parent_owner!(workflow)

  def assign_tester_role(tool, user) do
    %{crew: crew} = get_by_tool(tool, [:crew])

    if not auth_module().user_has_role?(user, crew, :tester) do
      auth_module().assign_role(user, crew, :tester)
    end
  end

  # Resolves the owner the way `can?/3` does: a role granted anywhere up the
  # tree applies here. Asking only the top entity would miss an owner assigned
  # on an intermediate node.
  defp parent_owner!(%struct{auth_node_id: _auth_node_id, id: id} = entity) do
    case auth_module().users_with_inherited_role(entity, :owner) do
      [owner | _] ->
        owner

      [] ->
        Logger.error("No owner found for #{inspect(struct)} #{id}")
        nil
    end
  end

  def expiration_timestamp(%{info: info}) do
    duration = Assignment.InfoModel.duration(info)
    timeout = max(@min_expiration_timeout, duration)

    Timestamp.naive_from_now(timeout)
  end

  def status(%{crew: crew} = assignment, user) do
    tasks = Crew.Public.list_tasks_for_user(crew, user)
    statuses = Enum.map(tasks, & &1.status)

    cond do
      Enum.member?(statuses, :rejected) -> :rejected
      Enum.member?(statuses, :pending) -> :pending
      # A counted task ended without completion (an Alliance couldn't take the
      # participant): no reward. An optional one doesn't decide the participation.
      Enum.any?(tasks, &counted_unavailable?(assignment, &1)) -> :unavailable
      Enum.member?(statuses, :completed) -> :completed
      true -> :accepted
    end
  end

  defp counted_unavailable?(assignment, %Crew.TaskModel{status: :unavailable} = task),
    do: counted_task?(assignment, task)

  defp counted_unavailable?(_assignment, %Crew.TaskModel{}), do: false

  # Whether the task's workflow item counts for finishing: a required item, or any item
  # of a workflow without required ones
  defp counted_task?(assignment, %Crew.TaskModel{} = task) do
    %{workflow: workflow} = Repo.preload(assignment, [workflow: :items], force: true)
    item_id = Assignment.Private.workflow_item_id(task)

    workflow
    |> counted_items()
    |> Enum.any?(&("#{&1.id}" == item_id))
  end

  def timestamp(%{crew: crew}, user) do
    crew
    |> Crew.Public.list_tasks_for_user(user)
    |> List.first()
    |> timestamp()
  end

  def timestamp(%{updated_at: updated_at}), do: updated_at
  def timestamp(_), do: nil

  def member?(%{crew: crew}, user) do
    Crew.Public.member?(crew, user)
  end

  def count_participants(%{crew: crew} = _assignment) do
    Crew.Public.count_participants(crew)
  end

  def count_participants_finished(%{crew: crew} = _assignment) do
    Crew.Public.count_participants_finished(crew)
  end

  @doc """
  Whether `user` may start work on `assignment`, by the crew page's rules: the assignment
  is online (or the user is a tester), the user signed its consent, and their account is
  activated (not needed for a tester). Needs the assignment's crew, consent agreement and
  consent periods.
  """
  def ready_for_work?(%Assignment.Model{status: status} = assignment, %User{id: user_id} = user) do
    tester? = tester?(assignment, user)

    (tester? or status == :online) and consent_signed?(assignment, user, tester?) and
      (tester? or Account.Public.activated?(user_id))
  end

  @doc """
  Whether `user` signed `assignment`'s consent. A tester previews it: they signed when their
  signature is on the latest version.
  """
  def consent_signed?(assignment, %User{id: user_id}, false),
    do: not Assignment.Private.no_consent?(assignment, user_id)

  def consent_signed?(%{consent_agreement: consent_agreement} = assignment, user, true) do
    if Assignment.Model.consent_on?(assignment) do
      revision = Consent.Public.latest_revision(consent_agreement, [:signatures])
      signature = Consent.Public.get_signature(consent_agreement, user)

      match?({%{id: id}, %{revision_id: id}}, {revision, signature})
    else
      true
    end
  end

  def tester?(%{crew: crew}, user_ref) do
    user_id = User.user_id(user_ref)
    auth_module().user_has_role?(user_id, crew, :tester)
  end

  def tester?(_, _), do: false

  @doc """
  Makes the user a tester of the assignment: a crew member with the tester role,
  so that previewing the study shows its tasks. Safe to call repeatedly and
  concurrently.
  """
  def ensure_tester(%Assignment.Model{crew: crew} = assignment, %User{} = user) do
    Crew.Public.ensure_member_with_role(crew, user, :tester, reset_opts(assignment))
  end

  def apply_member(id, user, identifier, reward_amount) when is_number(id) do
    get!(id, [:crew])
    |> apply_member(user, identifier, reward_amount)
  end

  def apply_member(%{crew: crew} = assignment, user, identifier, reward_amount) do
    if Crew.Public.member?(crew, user) do
      Crew.Public.get_member(crew, user)
    else
      expire_at = expiration_timestamp(assignment)

      Multi.new()
      |> Multi.run(:reward, fn _, _ ->
        run_create_reward(assignment, user, reward_amount)
      end)
      |> Multi.run(:member, fn _, _ ->
        run_apply_member(crew, user, identifier, expire_at, reset_opts(assignment))
      end)
      |> Multi.run(:panel_participant, fn _, _ ->
        {:ok, clear_panel_deactivation(assignment, user)}
      end)
      |> Repo.commit()
    end
  end

  def accept_member(%Assignment.Model{crew: crew}, user) do
    if member = Crew.Public.get_member(crew, user) do
      Signal.Public.dispatch!({:crew_member, :accepted}, %{crew_member: member})
    end
  end

  def expire_member(%Assignment.Model{crew: crew}, user) do
    if member = Crew.Public.get_member(crew, user) do
      Multi.new()
      |> Crew.Public.expire_member(member)
      |> Signal.Public.multi_dispatch({:crew_member, :expired}, message: %{crew_member: member})
      |> Repo.commit()
    else
      Logger.warning("Unable to expire member, probably expired already")
    end
  end

  defp run_create_reward(%Assignment.Model{fund: fund} = assignment, %User{} = user, amount) do
    reward_idempotence_key = reward_idempotence_key(assignment, user)

    case Fund.Public.create_reward(
           ensure_fund_currency(fund),
           amount,
           user,
           reward_idempotence_key
         ) do
      {:ok, %{reward: reward}} -> {:ok, reward}
      {:error, error} -> {:error, error}
    end
  end

  def run_apply_member(%Crew.Model{} = crew, user, identifier, expire_at, reset_opts) do
    case Crew.Public.apply_member(crew, user, identifier, expire_at, reset_opts) do
      {:ok, %{member: member}} -> {:ok, member}
      {:error, error} -> {:error, error}
    end
  end

  def reset_member(%{crew: crew} = assignment, user, opts \\ []) do
    # get member regardless expired state
    if member = Crew.Public.get_member_including_expired(crew, user, [:crew]) do
      expire_at = expiration_timestamp(assignment)

      member =
        Crew.Public.reset_member!(member, expire_at, Keyword.merge(opts, reset_opts(assignment)))

      clear_panel_deactivation(assignment, user)
      member
    else
      Logger.warning("Can not reset member for unknown user=#{user.id} in crew=#{crew.id}")
    end
  end

  # A participant made active again another way is no longer one a panel import
  # deactivated: a later import must not reactivate them (`Systems.Assignment.PanelImport`)
  defp clear_panel_deactivation(%Assignment.Model{id: assignment_id}, %{id: user_id}) do
    {count, _} =
      from(p in Assignment.PanelParticipantModel,
        where:
          p.assignment_id == ^assignment_id and p.user_id == ^user_id and
            not is_nil(p.deactivated_at)
      )
      |> Repo.update_all(set: [deactivated_at: nil, updated_at: NaiveDateTime.utc_now(:second)])

    count
  end

  @doc """
  Options for resetting a member of the assignment's crew. Tasks of deleted
  workflow items are expired and must stay expired when the member is reset,
  otherwise the participant can never finish again.
  """
  def reset_opts(%Assignment.Model{workflow_id: workflow_id}) do
    item_ids = workflow_id |> Workflow.Public.list_items() |> Enum.map(&"#{&1.id}")
    [revive?: &(Assignment.Private.workflow_item_id(&1) in [nil | item_ids])]
  end

  def cancel(%Assignment.Model{crew: crew} = assignment, user) do
    Multi.new()
    |> Crew.Public.cancel(crew, user)
    |> reject_reward(assignment, user)
    |> Repo.commit()
  end

  def cancel(id, user) do
    get!(id) |> cancel(user)
  end

  @doc """
    Lists the participants of the assignment.
    Returns a list of maps with the following keys:
    * `user_id`
    * `public_id`
    * `external_id`
    * `member_id`
  """
  def list_participants(%Assignment.Model{} = assignment) do
    participant_query(assignment)
    |> Repo.all()
  end

  def list_signatures(%Assignment.Model{consent_agreement_id: nil}) do
    []
  end

  def list_signatures(%Assignment.Model{} = assignment) do
    signature_query(assignment)
    |> Repo.all()
  end

  def list_tasks(%Assignment.Model{workflow: workflow}) do
    Workflow.Public.list_items(workflow)
  end

  def get_task(tool, identifier) do
    %{crew: crew} = Assignment.Public.get_by_tool(tool, [:crew])
    Crew.Public.get_task(crew, identifier)
  end

  def start_task(tool, identifier) do
    start_task(get_task(tool, identifier))
  end

  def start_task(%Crew.TaskModel{} = task) do
    member = get_member_by_task(task)

    if not Crew.Public.started?(member) do
      Signal.Public.dispatch!({:crew_member, :started}, %{crew_member: member})
    end

    Crew.Public.start_task(task)
  end

  def start_task(nil) do
    Logger.warning("Can not start task")
  end

  # def apply_member_and_complete_task(
  #       %Assignment.Model{crew: crew} = assignment,
  #       %User{} = user,
  #       identifier,
  #       reward_amount
  #     )
  #     when is_integer(reward_amount) do
  #   if not Crew.Public.member?(crew, user) do
  #     apply_member(assignment, user, identifier, reward_amount)
  #   end

  #   complete_task(crew, identifier)
  # end

  def complete_task(%Assignment.Model{crew: crew}, [_ | _] = identifier),
    do: complete_task(crew, identifier)

  def complete_task(%Crew.Model{} = crew, [_ | _] = identifier) do
    Crew.Public.get_task(crew, identifier)
    |> Crew.Public.complete_task!()
  end

  def complete_task(tool, %User{} = user) do
    %{crew: crew} = assignment = get_by_tool(tool, [:crew])
    item = Workflow.Public.get_item_by_tool(tool)

    with %Crew.MemberModel{} = member <- Crew.Public.get_member(crew, user),
         identifier = Assignment.Private.task_identifier(assignment, item, member),
         %Crew.TaskModel{status: :pending} = task <- Crew.Public.get_task(crew, identifier) do
      Crew.Public.complete_task(task)
    end
  end

  @doc """
    Is user excluded? from joining given assignment
  """
  def excluded?(%{id: to_id} = _assignment, %{id: user_id}) do
    from(assignment in Assignment.Model,
      join: exclude in Assignment.ExcludeModel,
      on: exclude.to_id == ^to_id,
      join: crew in Crew.Model,
      on: crew.id == assignment.crew_id,
      join: member in Crew.MemberModel,
      on: member.user_id == ^user_id,
      where: exclude.from_id == assignment.id,
      where: crew.id == member.crew_id,
      where: member.expired == false,
      preload: [crew: [:members]]
    )
    |> Repo.exists?()
  end

  def attention_list_enabled?(%{workflow: workflow}) do
    [tool] = Workflow.Model.flatten(workflow)
    Concept.ToolModel.attention_list_enabled?(tool)
  end

  def task_labels(%{workflow: workflow}) do
    [tool] = Workflow.Model.flatten(workflow)
    Concept.ToolModel.task_labels(tool)
  end

  def has_open_spots?(%{crew: _crew} = assignment) do
    open_spot_count(assignment) > 0
  end

  def has_open_spots?(_), do: false

  @doc """
  How many new members can be added to the assignment?
  """
  def open_spot_count(%{crew: crew, info: %{subject_count: subject_count}}) do
    subject_count =
      if subject_count do
        subject_count
      else
        0
      end

    participants = Crew.Public.count_participants(crew)
    max(0, subject_count - participants)
  end

  @doc """
  Returns true when the assignment's fund can cover at least one more
  participant's reward. Free assignments and virtual currencies always pass;
  a paid assignment without a resolvable legal-currency fund never passes.

  The available balance already excludes rewards reserved for in-flight
  participants: reserving a reward debits the fund's available account (and
  credits the reserve account), so `Fund.Model.amount_available/1` reflects
  only the genuinely unreserved balance.
  """
  def has_budget_capacity?(%Assignment.Model{} = assignment) do
    assignment
    |> Repo.preload([:info, fund: [:available, :currency]])
    |> budget_capacity()
  end

  defp budget_capacity(%Assignment.Model{info: %{subject_reward: reward}})
       when not (is_integer(reward) and reward > 0),
       do: true

  defp budget_capacity(%Assignment.Model{
         info: %{subject_reward: reward},
         fund: %Fund.Model{currency: %Fund.CurrencyModel{type: :legal}} = fund
       })
       when is_integer(reward) and reward > 0 do
    Fund.Model.amount_available(fund) >= reward
  end

  defp budget_capacity(%Assignment.Model{
         fund: %Fund.Model{currency: %Fund.CurrencyModel{type: :virtual}}
       }),
       do: true

  defp budget_capacity(%Assignment.Model{id: id}) do
    Logger.warning("[Assignment] paid assignment ##{id} has no resolvable fund; treating as full")
    false
  end

  def mark_expired_debug(%{info: %{duration: duration}, crew: crew} = _assignment, force) do
    expiration_timeout = max(@min_expiration_timeout, duration)
    Crew.Public.mark_expired_debug(crew, expiration_timeout, force)
  end

  # Crew
  def get_crew(%{crew_id: crew_id} = _assignment) do
    from(
      c in Crew.Model,
      where: c.id == ^crew_id
    )
    |> Repo.one()
  end

  def get_member_by_task(%Crew.TaskModel{} = task, preload \\ []) do
    member_id =
      Assignment.Private.member_id(task)
      |> String.to_integer()

    from(
      m in Crew.MemberModel,
      where: m.id == ^member_id
    )
    |> Repo.one()
    |> Repo.preload(preload)
  end

  @doc """
  Whether the member finished the required tasks of the assignment: the tasks of the
  workflow items marked required are all finished (completed, accepted or rejected).
  A workflow without required items counts all its items; an empty one is never finished.
  """
  def required_tasks_finished?(%Assignment.Model{} = assignment, %Crew.MemberModel{} = member) do
    %{crew: crew, workflow: workflow} =
      assignment = Repo.preload(assignment, [:crew, workflow: :items])

    case counted_items(workflow) do
      [] -> false
      items -> items_finished?(crew, assignment, items, member)
    end
  end

  def required_tasks_finished?(%Assignment.Model{}, nil), do: false

  @doc """
  Finishes the task's member when completing it finished their required tasks (see
  `required_tasks_finished_by?/2`; `task_before` is the task as it was before) and they
  weren't notified yet (see `finish_member/2`). Called in the transaction that completes
  the task. It first takes a lock per member for the rest of that transaction, so of two
  completions in overlapping transactions the later one sees the other's task finished.
  """
  def finish_if_required_tasks_finished_by(
        %Assignment.Model{} = assignment,
        %Crew.TaskModel{} = task_before
      ) do
    if member = get_member_by_task(task_before) do
      lock_finishing(member)

      if required_tasks_finished_by?(assignment, task_before) do
        finish_member(assignment, member)
      end
    end

    :ok
  end

  @doc """
  Finishes a member whose required tasks are finished but who wasn't finished when their
  last required task completed: one who finished the tasks that count now before their
  manuals stopped counting, or whose last open required item a researcher removed. Called
  when the member opens the assignment. Testers are skipped: they get no Monitor event,
  so nothing would stop every visit from notifying them again.
  """
  def finish_if_required_tasks_finished(
        %Assignment.Model{} = assignment,
        %Crew.MemberModel{} = member
      ) do
    %{user: user} = member = Repo.preload(member, :user)

    unless tester?(assignment, user) do
      {:ok, _} =
        Multi.new()
        |> Multi.run(:finish, fn _, _ -> finish_locked(assignment, member) end)
        |> Repo.commit()
    end

    :ok
  end

  def finish_if_required_tasks_finished(%Assignment.Model{}, nil), do: :ok

  # In a transaction, so the lock holds until the finish commits
  defp finish_locked(assignment, member) do
    lock_finishing(member)

    if required_tasks_finished?(assignment, member) do
      finish_member(assignment, member)
    end

    {:ok, member}
  end

  # Notifies the member once: dispatches `{:crew_member, :finished_tasks}`, which queues
  # `assignment_finished` for the panel and logs the Monitor's finished event, and completes
  # the participation (left as is when the Done button completed it already). The Monitor
  # event marks a notified member: every dispatch has logged it, also before the
  # participation recorded completion, so a member who has it gets nothing new.
  defp finish_member(assignment, member) do
    %{user: user} = member = Repo.preload(member, :user)

    unless Assignment.Private.finished_logged?(assignment, user) do
      {:ok, _} = complete_participation(assignment, user)
      Signal.Public.dispatch!({:crew_member, :finished_tasks}, %{crew_member: member})
    end
  end

  # A transaction-scoped advisory lock, so it can't deadlock with the row locks that
  # expiring or rejecting a member takes on the member, its participation and its tasks.
  defp lock_finishing(%Crew.MemberModel{id: member_id}) do
    Repo.query!("SELECT pg_advisory_xact_lock(hashtextextended($1, 0))", [
      "assignment_finish:member=#{member_id}"
    ])
  end

  @doc """
  Whether completing the task finishes its member's required tasks: the task, as it was
  before its completion, wasn't finished, it counts for `required_tasks_finished?/2`, and
  now all of them are finished.
  """
  def required_tasks_finished_by?(
        %Assignment.Model{} = assignment,
        %Crew.TaskModel{status: status} = task_before
      ) do
    status not in Crew.TaskStatus.finished_states() and
      required_task?(assignment, task_before) and
      required_tasks_finished?(assignment, get_member_by_task(task_before))
  end

  defp required_task?(assignment, task) do
    %{workflow: workflow} = Repo.preload(assignment, workflow: :items)
    item_id = Assignment.Private.workflow_item_id(task)

    workflow
    |> counted_items()
    |> Enum.any?(&("#{&1.id}" == item_id))
  end

  defp items_finished?(crew, assignment, items, member) do
    Enum.all?(items, &(task_status(crew, assignment, &1, member) in finished_states()))
  end

  defp task_status(crew, assignment, item, member) do
    identifier = Assignment.Private.task_identifier(assignment, item, member)

    case Crew.Public.get_task(crew, identifier) do
      %{status: status} -> status
      nil -> nil
    end
  end

  defp finished_states, do: Crew.TaskStatus.finished_states()

  # A counted item at an Alliance whose task of the member isn't completed
  defp alliance_task_without_result?(%Assignment.Model{} = assignment, %User{} = user) do
    %{crew: crew, workflow: workflow} =
      assignment =
      Repo.preload(assignment, [:crew, workflow: [items: [tool_ref: :alliance_tool]]],
        force: true
      )

    member = Crew.Public.get_member_including_expired(crew, user)

    workflow
    |> counted_items()
    |> Enum.filter(&at_alliance?/1)
    |> Enum.any?(&(is_nil(member) or task_status(crew, assignment, &1, member) != :completed))
  end

  defp at_alliance?(%Workflow.ItemModel{
         tool_ref: %{alliance_tool: %Alliance.ToolModel{alliance_id: alliance_id}}
       }),
       do: not is_nil(alliance_id)

  defp at_alliance?(%Workflow.ItemModel{}), do: false

  @doc """
  After an Alliance ended `task` without completion (`unavailable`: screened out, quota
  full): when the task counts for finishing, the member can't finish any more, so their
  spot opens for someone else and the reward reserved for them goes back to the fund. The
  member is expired, which frees the spot; their tasks stay as they are, so the
  unavailable task can't be started again, also not after the member is reset when they
  join again (a reset revives expired tasks only). An optional task changes nothing.
  """
  def release_member_after_unavailable(
        %Assignment.Model{} = assignment,
        %Crew.TaskModel{status: :unavailable} = task
      ) do
    with true <- counted_task?(assignment, task),
         %Crew.MemberModel{expired: false} = member <- get_member_by_task(task, [:user]) do
      %{user: user} = member

      Multi.new()
      |> Multi.update(:released_member, Crew.MemberModel.changeset(member, %{expired: true}))
      |> return_reserved_reward(assignment, user)
      |> Repo.commit()
    else
      _ -> {:ok, :nothing_to_release}
    end
  end

  defp return_reserved_reward(multi, assignment, user) do
    if Fund.Public.reward_has_outstanding_deposit?(reward_idempotence_key(assignment, user)),
      do: rollback_deposit(multi, assignment, user),
      else: multi
  end

  defp counted_items(%Workflow.Model{items: items}) do
    case Enum.filter(items, & &1.required) do
      [] -> items
      required_items -> required_items
    end
  end

  # Assignable

  def ready?(%{workflow: workflow}) do
    Workflow.Model.ready?(workflow)
  end

  def search_subject(%Assignment.Model{crew: crew}, %User{} = user) do
    member = Crew.Public.get_member(crew, user)
    tasks = Crew.Public.list_tasks_for_user(crew, member.user_id)
    {member, tasks}
  end

  def search_subject(%Assignment.Model{crew: crew}, public_id) do
    member = Crew.Public.subject(crew, public_id)
    tasks = Crew.Public.list_tasks_for_user(crew, member.user_id)
    {member, tasks}
  end

  def search_subject(%{} = tool, user) do
    search_subject(get_by_tool(tool, [:crew]), user)
  end

  def search_subject(nil, _), do: nil

  def expired_user_assignments(%NaiveDateTime{} = from) do
    from(a in Assignment.Model,
      inner_join: m in Crew.MemberModel,
      on: m.crew_id == a.crew_id,
      where: m.expired == true,
      where: m.expire_at >= ^from,
      select: {m.user_id, a.id}
    )
    |> Repo.all()
  end

  def rollback_expired_deposits() do
    one_day = 60 * 24
    from_one_day_ago = Timestamp.naive_from_now(-one_day)
    rollback_expired_deposits(from_one_day_ago)
  end

  def rollback_expired_deposits(%NaiveDateTime{} = from) do
    Multi.new()
    |> Multi.run(:rollback, fn _, _ ->
      expired_user_assignments(from)
      |> Enum.map(fn {user_id, assignment_id} ->
        reward_idempotence_key(assignment_id, user_id)
      end)
      |> Enum.filter(&Fund.Public.reward_has_outstanding_deposit?(&1))
      |> Enum.each(&Fund.Public.rollback_deposit(&1))

      {:ok, true}
    end)
    |> Repo.commit()
  end

  def rollback_deposit(%Multi{} = multi, %Assignment.Model{} = assignment, %User{} = user) do
    reward_idempotence_key = reward_idempotence_key(assignment, user)

    multi
    |> Fund.Public.rollback_deposit(reward_idempotence_key)
  end

  defp reject_reward(%Multi{} = multi, %Assignment.Model{} = assignment, %User{} = user) do
    case Fund.Public.get_reward(
           reward_idempotence_key(assignment, user),
           Fund.RewardModel.preload_graph(:full)
         ) do
      %Fund.RewardModel{} = reward -> Fund.Public.reject_reward(multi, reward)
      nil -> multi
    end
  end

  def get_reward(%Assignment.Model{} = assignment, %User{} = user, preload \\ []) do
    Fund.Public.get_reward(reward_idempotence_key(assignment, user), preload)
  end

  @doc """
  Marks a participation as complete — the participant has submitted their
  work (either by finishing the last task, or by explicitly clicking "I'm
  done"). Sets `completed_at`, flips the associated reward to
  `:pending_approval` (if any), and dispatches
  `{:assignment_participation, :completed}`. All three happen in one
  transaction; a failure anywhere rolls the whole thing back.

  Idempotent on `completed_at`: a second call is a no-op.

  Refused with `{:error, :signed_result_required}` while a counted task of the member at
  an Alliance isn't completed: only the Alliance's signed result completes such a task,
  so "I'm done" doesn't complete, or reward, a participation whose questionnaire the
  Alliance never reported as completed (never launched, still open, or `unavailable`).

  Downstream housekeeping (owner next-action, view refreshes) lives in
  `Assignment.Switch` and runs after the transaction commits.
  """
  def complete_participation(%Assignment.Model{} = assignment, %User{} = user) do
    if alliance_task_without_result?(assignment, user),
      do: {:error, :signed_result_required},
      else: complete_open_participation(assignment, user)
  end

  defp complete_open_participation(assignment, user) do
    case get_participation(assignment, user) do
      %Assignment.ParticipationModel{completed_at: %NaiveDateTime{}} = p ->
        {:ok, p}

      _ ->
        {:ok, participation} = obtain_participation(assignment, user)
        complete_participation(participation)
    end
  end

  def complete_participation(%Assignment.ParticipationModel{completed_at: %NaiveDateTime{}} = p),
    do: {:ok, p}

  def complete_participation(%Assignment.ParticipationModel{} = participation) do
    participation
    |> complete_participation_multi()
    |> Repo.commit()
    |> case do
      {:ok, %{assignment_participation: participation}} -> {:ok, participation}
      error -> error
    end
  end

  # Sets `completed_at` only where it is still empty, so of concurrent calls exactly one
  # completes the participation; only that one adds the reward step and the signal. The
  # other calls change nothing and don't fail, so they never roll back a transaction they
  # run in (such as the one completing a crew task).
  defp complete_participation_multi(%Assignment.ParticipationModel{} = participation) do
    %{id: id} = participation = Repo.preload(participation, :assignment)
    completed_at = Timestamp.naive_now()
    open = from(p in Assignment.ParticipationModel, where: p.id == ^id and is_nil(p.completed_at))

    Multi.new()
    |> Multi.update_all(:completed, open,
      set: [completed_at: completed_at, updated_at: completed_at]
    )
    |> Multi.merge(fn
      %{completed: {1, _}} ->
        Multi.new()
        |> Multi.put(:assignment_participation, %{participation | completed_at: completed_at})
        |> maybe_reward_step(participation, &Fund.Public.mark_pending_approval/2)
        |> Signal.Public.multi_dispatch({:assignment_participation, :completed})

      %{completed: {0, _}} ->
        Multi.put(Multi.new(), :assignment_participation, Repo.reload!(participation))
    end)
  end

  @doc """
  Marks a participation as accepted — the owner confirmed the contribution.
  Sets `accepted_at`, approves the associated reward (which triggers
  payout) if any, and dispatches `{:assignment_participation, :accepted}`.
  All in one transaction. Idempotent on `accepted_at`.

  Returns `{:error, :participation_already_rejected}` when the
  participation was previously rejected. Business rule: rejection
  reopens the assignment spot for a new participant, so accepting
  after a rejection would double-book. Any dispute resolution happens
  outside the system.
  """
  def accept_participation(id) when is_integer(id) do
    case Repo.get(Assignment.ParticipationModel, id) do
      nil -> {:error, :participation_not_found}
      participation -> accept_participation(participation)
    end
  end

  def accept_participation(%Assignment.ParticipationModel{accepted_at: %NaiveDateTime{}} = p),
    do: {:ok, p}

  def accept_participation(%Assignment.ParticipationModel{rejected_at: %NaiveDateTime{}}),
    do: {:error, :participation_already_rejected}

  def accept_participation(%Assignment.ParticipationModel{} = participation) do
    participation = Repo.preload(participation, :assignment)

    changeset =
      Assignment.ParticipationModel.changeset(participation, %{
        accepted_at: Timestamp.naive_now()
      })

    Multi.new()
    |> Multi.update(:assignment_participation, changeset)
    |> maybe_reward_step(participation, &Fund.Public.approve_reward/2)
    |> Signal.Public.multi_dispatch({:assignment_participation, :accepted})
    |> Repo.commit()
    |> case do
      {:ok, %{assignment_participation: participation}} -> {:ok, participation}
      error -> error
    end
  end

  @doc """
  Marks a participation as rejected — the owner declined the contribution.
  Sets `rejected_at` + `rejected_message` and rejects the associated reward
  (rolling the deposit back into the fund) if any, and dispatches
  `{:assignment_participation, :rejected}`. All in one transaction.
  Idempotent on `rejected_at`.

  Returns `{:error, :participation_already_accepted}` when the
  participation was previously accepted. Business rule: once accepted
  the reward has been approved and paid out; reversing that requires
  admin intervention at the Fund layer, not a routine reject.
  """
  def reject_participation(id, message) when is_integer(id) do
    case Repo.get(Assignment.ParticipationModel, id) do
      nil -> {:error, :participation_not_found}
      participation -> reject_participation(participation, message)
    end
  end

  def reject_participation(
        %Assignment.ParticipationModel{rejected_at: %NaiveDateTime{}} = p,
        _message
      ),
      do: {:ok, p}

  def reject_participation(
        %Assignment.ParticipationModel{accepted_at: %NaiveDateTime{}},
        _message
      ),
      do: {:error, :participation_already_accepted}

  def reject_participation(%Assignment.ParticipationModel{} = participation, message)
      when is_binary(message) or is_nil(message) do
    participation = Repo.preload(participation, :assignment)

    changeset =
      Assignment.ParticipationModel.changeset(participation, %{
        rejected_at: Timestamp.naive_now(),
        rejected_message: message
      })

    Multi.new()
    |> Multi.update(:assignment_participation, changeset)
    |> maybe_reward_step(participation, &Fund.Public.reject_reward/2)
    |> Signal.Public.multi_dispatch({:assignment_participation, :rejected})
    |> Repo.commit()
    |> case do
      {:ok, %{assignment_participation: participation}} -> {:ok, participation}
      error -> error
    end
  end

  # Load the reward and add the Fund step, or skip if there's no reward
  # (unpaid assignment, or the participation flow reached us before the
  # reward was ever created).
  defp maybe_reward_step(multi, %Assignment.ParticipationModel{} = participation, step) do
    with %Assignment.Model{fund_id: fund_id} <- participation.assignment,
         true <- not is_nil(fund_id),
         %Fund.RewardModel{} = reward <-
           Fund.Public.get_reward(
             reward_idempotence_key(participation),
             Fund.RewardModel.preload_graph(:full)
           ) do
      step.(multi, reward)
    else
      _ -> multi
    end
  end

  @doc """
  Users with `:owner` inherited on this assignment — typically the owner(s)
  of the containing project. Assignment auth nodes rarely carry direct owner
  assignments; inheritance is via the project node.
  """
  def owners(%Assignment.Model{} = assignment, preload \\ []) do
    auth_module().users_with_inherited_role(assignment, :owner, preload)
  end

  def rewarded_amount(%Assignment.Model{id: assignment_id}, %User{id: user_id}) do
    reward_idempotence_key = reward_idempotence_key(assignment_id, user_id)
    Fund.Public.rewarded_amount(reward_idempotence_key)
  end
end

defimpl Mica.Persister, for: Systems.Assignment.Model do
  def save(_assignment, changeset) do
    case Frameworks.Utility.EctoHelper.update_and_dispatch(changeset, :assignment) do
      {:ok, %{assignment: assignment}} ->
        {:ok, assignment}

      {:error, new_changeset} ->
        {:error, new_changeset}

      _ ->
        {:error, changeset}
    end
  end
end

defimpl Mica.Persister, for: Systems.Assignment.InfoModel do
  def save(_info, changeset) do
    case Frameworks.Utility.EctoHelper.update_and_dispatch(changeset, :assignment_info) do
      {:ok, %{assignment_info: assignment_info}} -> {:ok, assignment_info}
      _ -> {:error, changeset}
    end
  end
end
