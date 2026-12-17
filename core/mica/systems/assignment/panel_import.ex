defmodule Systems.Assignment.PanelImport do
  @moduledoc """
  Enrolls a panel's members on an assignment by CSV, by the panel contract
  (`core/docs/architecture/panels/contract.md`, §1.1) and
  `core/docs/architecture/panels/csv-import.md`.

  The CSV is the truth for the assignment's participants of that panel: an import adds the
  members it lists, makes deactivated ones active again, updates their labels, and
  deactivates the participants it leaves out, except those who already started. It never
  deletes a participant, and never changes a user that already exists.

  The flow: `parse/1` validates the whole file, `preview/3` shows what the import would do,
  and `commit/4` applies it in one transaction, working the change out again at that moment.

  An assignment's panel is the sign-in of the Alliance its questionnaire tasks go to
  (`panel/1`); only that panel's members are enrolled, found by the `sub` of its sign-in.
  """

  import Ecto.Query

  require Logger

  alias Ecto.Multi
  alias Mica.Repo
  alias Systems.Account
  alias Systems.Account.Auth.Methods
  alias Systems.Alliance
  alias Systems.Assignment
  alias Systems.Crew
  alias Systems.Org
  alias Systems.Workflow

  @columns ["sub", "label"]

  @typedoc "The panel of an assignment: its sign-in method and the organisation it belongs to."
  @type panel :: %{method: atom(), org_id: integer()}

  @typedoc "A valid row: the member's `sub`, the operator's label and its row in the file."
  @type row :: %{sub: String.t(), label: String.t() | nil, row: pos_integer()}

  @typedoc """
  A reason a file is rejected, for the row it is about (`nil` for the file or its header).
  Rows are numbered as in the file, the header being row 1.
  """
  @type error :: %{row: pos_integer() | nil, reason: atom(), value: String.t() | nil}

  # Panel

  @doc """
  The panel whose members the assignment enrolls: the sign-in of the Alliance its
  questionnaire tasks go to, when that sign-in finds members by `sub` (a provider with
  `get_user_by_sub/1`). `{:error, :no_panel}` when no task goes to such an Alliance,
  `{:error, :several_panels}` when tasks go to more than one panel.
  """
  @spec panel(Ecto.Schema.t()) :: {:ok, panel()} | {:error, :no_panel | :several_panels}
  def panel(%Assignment.Model{workflow_id: workflow_id}) do
    from(item in Workflow.ItemModel,
      join: tool_ref in Workflow.ToolRefModel,
      on: tool_ref.id == item.tool_ref_id,
      join: tool in Alliance.ToolModel,
      on: tool.id == tool_ref.alliance_tool_id,
      join: alliance in Alliance.Model,
      on: alliance.id == tool.alliance_id,
      where: item.workflow_id == ^workflow_id,
      distinct: true,
      select: {alliance.identity_provider, alliance.org_id}
    )
    |> Repo.all()
    |> panels()
    |> case do
      [] -> {:error, :no_panel}
      [panel] -> {:ok, panel}
      [_ | _] -> {:error, :several_panels}
    end
  end

  # Sign-in methods are only looked up for an assignment with an Alliance: a SaaS without
  # Alliances may configure none.
  defp panels([]), do: []

  defp panels(alliances) do
    methods = Map.new(panel_methods(), &{Atom.to_string(&1), &1})

    for {identity_provider, org_id} <- alliances,
        {:ok, method} <- [Map.fetch(methods, identity_provider)],
        do: %{method: method, org_id: org_id}
  end

  @doc """
  The sign-in methods whose members form a panel, such as `:centerdata`: an Alliance with
  one of these as its `identity_provider` is a panel's survey host.
  """
  def panel_methods do
    for method <- Methods.satellite_providers(), member_sign_in?(method), do: method
  end

  defp member_sign_in?(method) do
    provider = Methods.provider_module(method)

    Code.ensure_loaded?(provider) and function_exported?(provider, :panel?, 0) and
      provider.panel?()
  end

  @doc """
  Whether `user` may import the panel's members on the assignment: its template offers the
  import (Participants flag `:panel_import`), and `user` is an operator of the assignment
  (who may edit it) who is a member of the panel's organisation.
  """
  @spec may_import?(Account.User.t() | nil, Ecto.Schema.t(), panel()) :: boolean()
  def may_import?(%Account.User{} = user, %Assignment.Model{} = assignment, %{org_id: org_id}) do
    offered?(assignment) and
      Mica.Authorization.can_access?(user, assignment, Assignment.ContentPage) and
      Org.Public.member?(Org.Public.get_node!(org_id), user)
  end

  def may_import?(_user, _assignment, _panel), do: false

  defp offered?(assignment) do
    case Assignment.Template.tabs(Assignment.Private.get_template(assignment))[:participants] do
      {_title, %Assignment.Template.Flags.Participants{panel_import: true}} -> true
      _ -> false
    end
  end

  @doc """
  The `sub` the assignment's data knows `user_id` by: the one an import enrolled them with,
  the id the panel's own sign-in gives them (`PanelParticipantModel`, `enrolled_sub`).
  `nil` for a participant who joined another way. The participant export reads the same
  column (`Assignment.Queries.participant_query/1`).
  """
  @spec member_sub(Ecto.Schema.t(), integer()) :: String.t() | nil
  def member_sub(%Assignment.Model{id: assignment_id}, user_id) do
    from(p in Assignment.PanelParticipantModel,
      where: p.assignment_id == ^assignment_id and p.user_id == ^user_id,
      select: p.enrolled_sub
    )
    |> Repo.one()
  end

  # Parsing

  @doc """
  Parses and validates a whole CSV file (RFC 4180, UTF-8 with an optional BOM, a header row,
  columns in any order, LF or CRLF). Columns other than `sub` and `label` are ignored.
  Rejected, with every error found: a missing `sub` column, a repeated `sub` or `label`
  column, a row that can't be read, an empty `sub`, a `sub` the panel's sign-in would always
  refuse (`Account.Auth.valid_member_sub?/1`), and a `sub` listed twice, also in other letter
  case: their addresses would be the same at sign-in.
  Blank lines are skipped. A file of more than 50,000 members is rejected: an import applies
  in a single transaction.
  """
  @spec parse(binary()) :: {:ok, [row()]} | {:error, [error()]}
  def parse(content) when is_binary(content) do
    content = String.replace_prefix(content, "\uFEFF", "")

    if String.valid?(content) do
      [content]
      |> CSV.decode(validate_row_length: false)
      |> Stream.with_index(1)
      |> Enum.reject(fn {decoded, _row} -> blank?(decoded) end)
      |> parse_rows()
    else
      {:error, [error(nil, :not_utf8)]}
    end
  end

  defp blank?({:ok, fields}), do: Enum.all?(fields, &(&1 == ""))
  defp blank?(_), do: false

  defp parse_rows([]), do: {:error, [error(nil, :no_header)]}

  defp parse_rows([{{:ok, header}, _row} | rows]) do
    case header_errors(header) do
      [] -> parse_body(header, rows)
      errors -> {:error, errors}
    end
  end

  defp parse_rows([{{:error, _message}, row} | _rows]), do: {:error, [error(row, :unreadable)]}

  defp header_errors(header) do
    repeated =
      for {column, count} <- Enum.frequencies(header),
          count > 1,
          column in @columns,
          do: error(nil, :repeated_column, column)

    missing = if "sub" in header, do: [], else: [error(nil, :missing_sub_column)]

    missing ++ repeated
  end

  @max_rows 50_000

  defp parse_body(_header, rows) when length(rows) > @max_rows,
    do: {:error, [error(nil, :too_many_rows, Integer.to_string(@max_rows))]}

  defp parse_body(header, rows) do
    width = length(header)

    {parsed, errors, _seen} =
      Enum.reduce(rows, {[], [], MapSet.new()}, fn {decoded, row}, acc ->
        decoded |> parse_row(header, width) |> collect(row, acc)
      end)

    case errors do
      [] -> {:ok, Enum.reverse(parsed)}
      _ -> {:error, Enum.reverse(errors)}
    end
  end

  @doc """
  Checks parsed rows against the panel's members Next knows: a `sub` that differs only in
  letter case from a known member's `sub` is refused (`:case_conflict`). Sign-in tells them
  apart, but their `<name>+<sub>` addresses would be the same, so one person could get two
  accounts or none.
  """
  @spec check(panel(), [row()]) :: :ok | {:error, [error()]}
  def check(%{method: method}, rows) do
    satellite = Methods.satellite(method)
    by_key = Map.new(rows, &{String.downcase(&1.sub), &1})

    from(s in satellite,
      where: fragment("lower(?)", s.sub) in ^Map.keys(by_key),
      select: s.sub
    )
    |> Repo.all()
    |> Enum.flat_map(fn known ->
      case Map.fetch!(by_key, String.downcase(known)) do
        %{sub: ^known} -> []
        %{sub: sub, row: row} -> [error(row, :case_conflict, sub)]
      end
    end)
    |> case do
      [] -> :ok
      errors -> {:error, Enum.sort_by(errors, & &1.row)}
    end
  end

  defp collect({:ok, %{sub: sub} = parsed_row}, row, {parsed, errors, seen}) do
    parsed_row = Map.put(parsed_row, :row, row)
    key = String.downcase(sub)

    if MapSet.member?(seen, key),
      do: {parsed, [error(row, :duplicate_sub, sub) | errors], seen},
      else: {[parsed_row | parsed], errors, MapSet.put(seen, key)}
  end

  defp collect({:error, reason, value}, row, {parsed, errors, seen}),
    do: {parsed, [error(row, reason, value) | errors], seen}

  defp parse_row({:ok, fields}, header, width) when length(fields) == width do
    values = header |> Enum.zip(fields) |> Map.new()
    sub = Map.fetch!(values, "sub")

    cond do
      sub == "" -> {:error, :empty_sub, nil}
      not Account.Auth.valid_member_sub?(sub) -> {:error, :invalid_sub, sub}
      true -> {:ok, %{sub: sub, label: label(values)}}
    end
  end

  defp parse_row({:ok, _fields}, _header, _width), do: {:error, :wrong_field_count, nil}
  defp parse_row({:error, _message}, _header, _width), do: {:error, :unreadable, nil}

  defp label(%{"label" => label}) when label != "", do: label
  defp label(_values), do: nil

  defp error(row, reason, value \\ nil), do: %{row: row, reason: reason, value: value}

  # Preview and commit

  @doc """
  What importing `rows` would do now (`report/1`): the members to add, those to make active
  again, those whose label changes, the participants to deactivate, and those kept because
  they already started.
  """
  @spec preview(Ecto.Schema.t(), panel(), [row()]) :: map()
  def preview(%Assignment.Model{} = assignment, panel, rows) do
    assignment
    |> Repo.preload(:crew)
    |> plan(panel, rows)
    |> report()
  end

  @doc """
  Applies an import in one transaction, working out the change again at that moment, so a
  participant who started after the preview is kept. Returns the change applied
  (`report/1`), or `{:error, reason}` when nothing was applied. An import is not recorded:
  there is no import history.
  """
  @spec commit(Ecto.Schema.t(), panel(), [row()]) :: {:ok, map()} | {:error, term()}
  def commit(%Assignment.Model{} = assignment, %{method: method} = panel, rows) do
    assignment = Repo.preload(assignment, :crew)

    Multi.new()
    |> Multi.run(:lock, fn repo, _changes -> lock_crew(repo, assignment.crew) end)
    |> Multi.run(:check, fn _repo, _changes ->
      with :ok <- check(panel, rows), do: {:ok, :checked}
    end)
    |> Multi.run(:plan, fn _repo, _changes -> {:ok, plan(assignment, panel, rows)} end)
    |> Multi.run(:applied, fn _repo, %{plan: plan} -> apply_plan(assignment, method, plan) end)
    |> run(assignment)
  end

  defp run(multi, %Assignment.Model{id: assignment_id}) do
    case Repo.commit(multi, timeout: :timer.minutes(5)) do
      {:ok, %{applied: applied}} ->
        {:ok, report(applied)}

      {:error, step, reason, _changes} ->
        Logger.error(
          "[PanelImport] not applied at #{step}: #{reason(reason)}, assignment=#{assignment_id}"
        )

        {:error, reason}
    end
  rescue
    # Adding a participant raises when the fund can't reserve their reward
    exception ->
      Logger.error(
        "[PanelImport] not applied: #{Exception.message(exception)}, assignment=#{assignment_id}"
      )

      {:error, :not_applied}
  end

  defp reason(%Ecto.Changeset{errors: errors}), do: inspect(Keyword.keys(errors))
  defp reason(reason), do: inspect(reason)

  @doc """
  A plan as shown before and after an import: the number of members per change
  (`"added"`, `"reactivated"`, `"relabeled"`, `"unchanged"`, `"ended"`: listed but their
  participation ended another way, left as it is, `"deactivated"`, `"kept_started"`: left
  out but engaged), and under `"subs"` the members' subs per change, all but unchanged.
  """
  def report(plan) do
    counts = Map.new(plan, fn {action, entries} -> {Atom.to_string(action), length(entries)} end)

    subs =
      for {action, entries} <- plan, action != :unchanged, into: %{} do
        {Atom.to_string(action), entries |> Enum.map(& &1.sub) |> Enum.sort()}
      end

    Map.put(counts, "subs", subs)
  end

  defp lock_crew(repo, %Crew.Model{id: crew_id}) do
    {:ok, repo.one!(from(crew in Crew.Model, where: crew.id == ^crew_id, lock: "FOR UPDATE"))}
  end

  @empty_plan %{
    added: [],
    reactivated: [],
    relabeled: [],
    unchanged: [],
    ended: [],
    deactivated: [],
    kept_started: []
  }

  # A listed member whose participation is expired is made active again only when an import
  # deactivated them (`deactivated_at`); a participation that ended another way (declined
  # consent, contribution rejected, screened out) stays ended (`:ended`).
  defp plan(%Assignment.Model{crew: crew} = assignment, %{method: method}, rows) do
    satellite = Methods.satellite(method)
    subs = Enum.map(rows, & &1.sub)

    users =
      from(s in satellite, where: s.sub in ^subs, select: {s.sub, s.user_id})
      |> Repo.all()
      |> Map.new()

    members =
      from(m in Crew.MemberModel,
        where: m.crew_id == ^crew.id and m.user_id in ^Map.values(users)
      )
      |> Repo.all()
      |> Map.new(&{&1.user_id, &1})

    participants = panel_participant_rows(assignment)

    listed =
      Enum.map(rows, fn %{sub: sub, label: label} = row ->
        user_id = Map.get(users, sub)
        member = Map.get(members, user_id)
        entry = Map.merge(row, %{user_id: user_id, member: member})
        {action(member, Map.get(participants, user_id), label), entry}
      end)

    listed_users = MapSet.new(users, fn {_sub, user_id} -> user_id end)
    engaged = engaged_users(assignment)

    left_out =
      crew
      |> panel_participants(satellite)
      |> Enum.reject(&MapSet.member?(listed_users, &1.user_id))
      |> Enum.map(fn %{user_id: user_id} = entry ->
        if MapSet.member?(engaged, user_id),
          do: {:kept_started, entry},
          else: {:deactivated, entry}
      end)

    grouped =
      Enum.group_by(
        listed ++ left_out,
        fn {action, _entry} -> action end,
        fn {_action, entry} -> entry end
      )

    Map.merge(@empty_plan, grouped)
  end

  defp action(nil, _participant, _label), do: :added

  defp action(%Crew.MemberModel{expired: true}, %{deactivated_at: %DateTime{}}, _label),
    do: :reactivated

  defp action(%Crew.MemberModel{expired: true}, _participant, _label), do: :ended

  defp action(_member, %{label: label}, label), do: :unchanged
  defp action(_member, nil, nil), do: :unchanged
  defp action(_member, _participant, _label), do: :relabeled

  defp panel_participant_rows(%Assignment.Model{id: assignment_id}) do
    from(p in Assignment.PanelParticipantModel,
      where: p.assignment_id == ^assignment_id,
      select: {p.user_id, %{label: p.label, deactivated_at: p.deactivated_at}}
    )
    |> Repo.all()
    |> Map.new()
  end

  # The crew's active participants who are members of the panel
  defp panel_participants(%Crew.Model{id: crew_id, auth_node_id: auth_node_id}, satellite) do
    from(m in Crew.MemberModel,
      join: s in ^Ecto.Queryable.to_query(satellite),
      on: s.user_id == m.user_id,
      join: ra in Mica.Authorization.RoleAssignment,
      on:
        ra.principal_id == m.user_id and ra.node_id == ^auth_node_id and
          ra.role == :participant,
      where: m.crew_id == ^crew_id and m.expired == false,
      select: %{user_id: m.user_id, sub: s.sub, member: m}
    )
    |> Repo.all()
  end

  # Who engaged with the assignment (csv-import.md: "a participant session/state record
  # exists"): a live crew task of theirs exists, created when they open their work, or they
  # signed the assignment's consent.
  defp engaged_users(%Assignment.Model{crew: %Crew.Model{id: crew_id}} = assignment) do
    tasks =
      from(t in Crew.TaskModel,
        join: ra in Mica.Authorization.RoleAssignment,
        on: ra.node_id == t.auth_node_id and ra.role == :owner,
        where: t.crew_id == ^crew_id and t.expired == false,
        distinct: true,
        select: ra.principal_id
      )
      |> Repo.all()

    MapSet.new(tasks ++ signed_consent(assignment))
  end

  defp signed_consent(%Assignment.Model{consent_agreement_id: nil}), do: []

  defp signed_consent(%Assignment.Model{} = assignment) do
    assignment |> Assignment.Queries.signature_query() |> Repo.all()
  end

  defp signed_consent?(%Assignment.Model{consent_agreement_id: nil}, _user_id), do: false

  defp signed_consent?(%Assignment.Model{} = assignment, user_id) do
    assignment
    |> Assignment.Queries.signature_query()
    |> where([signature: signature], signature.user_id == ^user_id)
    |> Repo.exists?()
  end

  # Deactivations first, each checking again under a lock that the participant hasn't engaged
  defp apply_plan(assignment, method, plan) do
    with {:ok, deactivated, engaged} <- deactivate_all(assignment, plan.deactivated),
         :ok <- each(plan.added, &add(assignment, method, &1, &1.sub)),
         :ok <- each(plan.reactivated, &add(assignment, method, &1, nil)),
         :ok <- each(plan.relabeled, &put_label(assignment, &1.user_id, &1.label)) do
      {:ok, %{plan | deactivated: deactivated, kept_started: engaged ++ plan.kept_started}}
    end
  end

  defp deactivate_all(assignment, entries) do
    Enum.reduce_while(entries, {:ok, [], []}, fn entry, {:ok, deactivated, engaged} ->
      case deactivate(assignment, entry) do
        {:ok, :deactivated} -> {:cont, {:ok, [entry | deactivated], engaged}}
        {:ok, :engaged} -> {:cont, {:ok, deactivated, [entry | engaged]}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  defp each(entries, fun) do
    Enum.reduce_while(entries, :ok, fn entry, :ok ->
      case fun.(entry) do
        {:ok, _} -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  # `enrolled_sub` for a participant whose participation this import creates (`:added`)
  defp add(assignment, method, %{sub: sub, label: label}, enrolled_sub) do
    with {:ok, %{user: user}} <- Account.Auth.enroll_member(method, sub),
         {:ok, _} <- Assignment.Public.add_participant!(assignment, user) do
      put_label(assignment, user.id, label, enrolled_sub)
    end
  end

  # Also clears `deactivated_at`: the participant is active. Never clears `enrolled_sub`.
  defp put_label(%Assignment.Model{id: assignment_id}, user_id, label, enrolled_sub \\ nil) do
    now = NaiveDateTime.utc_now(:second)
    set = [label: label, deactivated_at: nil, updated_at: now]
    set = if enrolled_sub, do: [{:enrolled_sub, enrolled_sub} | set], else: set

    %Assignment.PanelParticipantModel{
      assignment_id: assignment_id,
      user_id: user_id,
      enrolled_sub: enrolled_sub
    }
    |> Assignment.PanelParticipantModel.changeset(%{label: label})
    |> Repo.insert(on_conflict: [set: set], conflict_target: [:assignment_id, :user_id])
  end

  defp mark_deactivated(%Assignment.Model{id: assignment_id}, user_id) do
    now = DateTime.utc_now(:second)

    %Assignment.PanelParticipantModel{
      assignment_id: assignment_id,
      user_id: user_id,
      deactivated_at: now
    }
    |> Repo.insert(
      on_conflict: [set: [deactivated_at: now, updated_at: NaiveDateTime.utc_now(:second)]],
      conflict_target: [:assignment_id, :user_id]
    )
  end

  # Locks the participant's live tasks, so none starts between this check and the expiry
  defp deactivate(assignment, %{
         user_id: user_id,
         member: %Crew.MemberModel{crew_id: crew_id} = member
       }) do
    tasks? =
      from(t in Crew.TaskModel,
        join: ra in Mica.Authorization.RoleAssignment,
        on: ra.node_id == t.auth_node_id and ra.role == :owner and ra.principal_id == ^user_id,
        where: t.crew_id == ^crew_id and t.expired == false,
        lock: "FOR UPDATE",
        select: t.id
      )
      |> Repo.all()
      |> Enum.any?()

    if tasks? or signed_consent?(assignment, user_id) do
      {:ok, :engaged}
    else
      with {:ok, _} <- Multi.new() |> Crew.Public.expire_member(member) |> Repo.commit(),
           {:ok, _} <- mark_deactivated(assignment, user_id) do
        {:ok, :deactivated}
      end
    end
  end
end
