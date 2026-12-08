defmodule Systems.Pool.Public do
  use Mica, :public
  use Mica.FeatureFlags

  use Gettext, backend: MicaWeb.Gettext
  import Ecto.Query, warn: false
  import Systems.Pool.Queries

  alias Ecto.Multi
  alias Ecto.Changeset
  alias Frameworks.Signal
  alias Frameworks.Concept.Directable

  alias Mica.Repo

  alias Systems.Account
  alias Systems.Pool
  alias Systems.Bookkeeping
  alias Systems.NextAction
  alias Systems.Org

  def list(preload \\ []) do
    Repo.all(Pool.Model) |> Repo.preload(preload)
  end

  def list_active(preload \\ []) do
    from(pool in Pool.Model,
      where: pool.archived == false,
      order_by: [asc: :director, asc: :name],
      preload: ^preload
    )
    |> Repo.all()
  end

  def list_owned(user, preload \\ []) do
    node_ids =
      auth_module().query_node_ids(
        role: :owner,
        principal: user
      )

    from(p in Pool.Model,
      where: p.auth_node_id in subquery(node_ids),
      order_by: [desc: p.updated_at],
      preload: ^preload
    )
    |> Repo.all()
  end

  def list_by_participant(%Account.User{} = user, preload \\ []) do
    pool_query(user, :participant)
    |> Repo.all()
    |> Repo.preload(preload)
  end

  def list_by_orgs(orgs, preload \\ [])

  def list_by_orgs([%Org.NodeModel{} | _] = orgs, preload) do
    orgs
    |> Enum.map(& &1.id)
    |> list_by_orgs(preload)
  end

  def list_by_orgs([head | _] = orgs, preload) when is_integer(head) do
    from(p in Pool.Model,
      inner_join: o in Org.NodeModel,
      on: o.id == p.org_id,
      where: o.id in ^orgs,
      order_by: [desc: p.inserted_at],
      preload: ^preload
    )
    |> Repo.all()
  end

  def list_by_org(org_identifier, preload \\ []) when is_list(org_identifier) do
    from(p in Pool.Model,
      inner_join: o in Org.NodeModel,
      on: o.id == p.org_id,
      where: o.identifier == ^org_identifier,
      preload: ^preload
    )
    |> Repo.all()
  end

  def list_by_director(director, preload \\ []) do
    from(pool in Pool.Model,
      where: pool.director == ^director,
      preload: ^preload
    )
    |> Repo.all()
  end

  def list_submissions do
    Repo.all(Pool.SubmissionModel)
  end

  def list_submissions(status, preload \\ [:criteria]) do
    from(submission in Pool.SubmissionModel,
      where: submission.status == ^status,
      preload: ^preload
    )
    |> Repo.all()
  end

  def submit(%Pool.SubmissionModel{id: id, pool: pool}) do
    Directable.director(pool).submit(id)
  end

  def list_directors() do
    from(p in Pool.Model,
      distinct: true,
      select: p.director
    )
    |> Repo.all()
    |> Enum.map(&Directable.director/1)
  end

  def list_participants(%Pool.Model{} = pool, preload \\ []) do
    auth_module().users_with_role(pool, :participant, preload)
  end

  @doc """
  Like `list_participants/2` but returns `{user, added_at}` tuples where
  `added_at` is the timestamp at which the `:participant` role was granted
  on the pool's auth_node.
  """
  def list_participants_with_added_at(%Pool.Model{auth_node_id: auth_node_id}) do
    rows =
      from(ra in Mica.Authorization.RoleAssignment,
        join: u in Account.User,
        on: u.id == ra.principal_id,
        where: ra.node_id == ^auth_node_id and ra.role == :participant,
        select: {u, ra.inserted_at}
      )
      |> Repo.all()

    profiles_by_id =
      rows
      |> Enum.map(&elem(&1, 0))
      |> Repo.preload(:profile)
      |> Map.new(&{&1.id, &1.profile})

    Enum.map(rows, fn {user, added_at} ->
      {%{user | profile: Map.get(profiles_by_id, user.id)}, added_at}
    end)
  end

  @doc """
  Whether `user` can manage `pool` from the Pool Admin page.

  System admins can manage any pool. Otherwise the user must be an owner
  of the org that the pool belongs to.
  """
  def can_manage?(%Pool.Model{org: nil}, _), do: false

  def can_manage?(%Pool.Model{org: %Org.NodeModel{} = org}, %Account.User{} = user) do
    Org.Public.can_manage?(org, user)
  end

  def can_manage?(%Pool.Model{} = pool, %Account.User{} = user) do
    pool |> Repo.preload(:org) |> can_manage?(user)
  end

  def can_manage?(_, _), do: false

  # Researcher list

  @doc """
  The researchers on the pool's researcher list, oldest first, each as
  `%{user: user, invited_by: user | nil, invited_at: naive_datetime}`. Both
  users come with their profile. `invited_by` is nil when no one is recorded,
  for instance when the inviting account was deleted.
  """
  def list_researchers(%Pool.Model{id: pool_id, auth_node_id: auth_node_id}) do
    rows =
      from(ra in researcher_role_query(auth_node_id),
        join: u in Account.User,
        on: u.id == ra.principal_id,
        left_join: r in Pool.ResearcherModel,
        on: r.pool_id == ^pool_id and r.user_id == u.id and is_nil(r.removed_at),
        left_join: i in Account.User,
        on: i.id == r.invited_by_id,
        order_by: [asc: ra.inserted_at, asc: u.id],
        select: %{user: u, invited_by: i, invited_at: ra.inserted_at}
      )
      |> Repo.all()

    profiles_by_id =
      rows
      |> Enum.flat_map(&[&1.user, &1.invited_by])
      |> Enum.reject(&is_nil/1)
      |> Repo.preload(:profile)
      |> Map.new(&{&1.id, &1.profile})

    Enum.map(rows, fn %{user: user, invited_by: invited_by} = row ->
      %{
        row
        | user: with_profile(user, profiles_by_id),
          invited_by: with_profile(invited_by, profiles_by_id)
      }
    end)
  end

  defp with_profile(nil, _profiles_by_id), do: nil

  defp with_profile(%Account.User{id: id} = user, profiles_by_id),
    do: %{user | profile: Map.get(profiles_by_id, id)}

  @doc """
  Whether `user` is on the pool's researcher list: the `:beneficiary` role on the
  pool's own auth node. Managing the pool or a role elsewhere doesn't count.
  The pool can also be given by slug, found with `get_by_org_slug/1`; a pool
  that isn't found, also an archived one or one in an archived organisation,
  has no one on its list.
  """
  def researcher?(%Pool.Model{auth_node_id: auth_node_id}, %Account.User{id: user_id}) do
    from(ra in researcher_role_query(auth_node_id), where: ra.principal_id == ^user_id)
    |> Repo.exists?()
  end

  def researcher?(pool_slug, %Account.User{} = user) when is_atom(pool_slug) do
    if pool = get_by_org_slug(pool_slug) do
      researcher?(pool, user)
    else
      false
    end
  end

  @doc """
  Puts `user` on the pool's researcher list, records that `invited_by` invited
  them and gives them the `Pool.NextActions.CreateStudies` To-do. Dispatches
  `{:pool, :researchers_updated}`.

  Returns `{:error, :forbidden}` when `invited_by` can't manage the pool and
  `{:error, :participant_account}` when `user` isn't a researcher account. A user
  already on the list stays on it unchanged.
  """
  def add_researcher(%Pool.Model{} = pool, %Account.User{} = user, %Account.User{} = invited_by) do
    cond do
      not can_manage?(pool, invited_by) -> {:error, :forbidden}
      not researcher_account?(user) -> {:error, :participant_account}
      true -> insert_researcher(pool, user, invited_by)
    end
  end

  @doc """
  Whether `user` is a researcher account, the only kind of account that can be
  put on a pool's researcher list.
  """
  def researcher_account?(%Account.User{creator: true}), do: true
  def researcher_account?(_), do: false

  defp insert_researcher(%Pool.Model{id: pool_id} = pool, user, invited_by) do
    Multi.new()
    |> Multi.run(:role, fn _, _ -> insert_researcher_role(pool, user) end)
    |> Multi.update_all(:stale_researcher, current_researcher_query(pool, user),
      set: [removed_at: DateTime.utc_now() |> DateTime.truncate(:second)]
    )
    |> Multi.insert(:researcher, Pool.ResearcherModel.invite_changeset(pool, user, invited_by))
    |> commit_researchers_update(pool, user, fn ->
      NextAction.Public.create_next_action(user, Pool.NextActions.CreateStudies,
        key: "#{pool_id}",
        params: %{pool_id: pool_id, pool_name: Pool.Model.title(pool)}
      )
    end)
  end

  # A researcher already on the list, also through an add of the same researcher
  # that committed first, leaves nothing to insert: this add changes nothing.
  defp insert_researcher_role(pool, user) do
    auth_module().build_role_assignment(user, pool, :beneficiary)
    |> Repo.insert(on_conflict: :nothing)
    |> case do
      {:ok, %{id: nil}} -> {:error, :already_added}
      result -> result
    end
  end

  @doc """
  Takes `user` off the pool's researcher list, records that `removed_by` removed
  them and clears their `Pool.NextActions.CreateStudies` To-do. Dispatches
  `{:pool, :researchers_updated}`.

  Returns `{:error, :forbidden}` when `removed_by` can't manage the pool. A user
  who isn't on the list changes nothing.
  """
  def remove_researcher(
        %Pool.Model{} = pool,
        %Account.User{} = user,
        %Account.User{} = removed_by
      ) do
    cond do
      not can_manage?(pool, removed_by) -> {:error, :forbidden}
      not researcher?(pool, user) -> :ok
      true -> delete_researcher(pool, user, removed_by)
    end
  end

  defp delete_researcher(
         %Pool.Model{id: pool_id, auth_node_id: auth_node_id} = pool,
         %Account.User{id: user_id} = user,
         %Account.User{id: removed_by_id}
       ) do
    Multi.new()
    |> Multi.delete_all(
      :role,
      from(ra in researcher_role_query(auth_node_id), where: ra.principal_id == ^user_id)
    )
    |> Multi.update_all(:researcher, current_researcher_query(pool, user),
      set: [
        removed_at: DateTime.utc_now() |> DateTime.truncate(:second),
        removed_by_id: removed_by_id
      ]
    )
    |> commit_researchers_update(pool, user, fn ->
      NextAction.Public.clear_next_action(user, Pool.NextActions.CreateStudies, key: "#{pool_id}")
    end)
  end

  # The To-do change and the signals it and the list change send reach open pages
  # (menu badge, To-do page, the pool's pages), so they run only once the list
  # change has committed (`Repo.after_commit/1`).
  defp commit_researchers_update(multi, pool, user, update_next_action) do
    multi
    |> Multi.run(:after_commit, fn _, _ ->
      Repo.after_commit(update_next_action)

      Repo.after_commit(fn ->
        Signal.Public.dispatch!({:pool, :researchers_updated}, %{pool: pool, user: user})
      end)

      {:ok, nil}
    end)
    |> Repo.commit()
    |> case do
      {:ok, _} -> :ok
      {:error, :role, :already_added, _} -> :ok
      {:error, _, reason, _} -> {:error, reason}
    end
  end

  defp researcher_role_query(auth_node_id) do
    from(ra in Mica.Authorization.RoleAssignment,
      where: ra.node_id == ^auth_node_id and ra.role == :beneficiary
    )
  end

  defp current_researcher_query(%Pool.Model{id: pool_id}, %Account.User{id: user_id}) do
    from(r in Pool.ResearcherModel,
      where: r.pool_id == ^pool_id and r.user_id == ^user_id and is_nil(r.removed_at)
    )
  end

  def list_participant_ids do
    pool_ids =
      from(p in Pool.Model, select: p.auth_node_id)
      |> Repo.all()

    from(ra in Mica.Authorization.RoleAssignment,
      where: ra.node_id in ^pool_ids and ra.role == :participant,
      select: ra.principal_id
    )
    |> Repo.all()
    |> Enum.uniq()
  end

  def get!(id, preload \\ []), do: Repo.get!(Pool.Model, id) |> Repo.preload(preload)
  def get(id, preload \\ []), do: Repo.get(Pool.Model, id) |> Repo.preload(preload)

  def get_by_name(name, preload \\ [])

  def get_by_name(name, preload) when is_atom(name),
    do: get_by_name(Atom.to_string(name), preload)

  def get_by_name(name, preload) do
    Repo.get_by(Pool.Model, name: name)
    |> Repo.preload(preload)
  end

  def get_by_names(names, preload \\ []) do
    names = map_string(names)

    from(p in Pool.Model,
      where: p.name in ^names,
      preload: ^preload
    )
    |> Repo.all()
  end

  def get_panl(preload \\ []) do
    get_by_name("Panl", preload)
  end

  def get_by_submission!(submission, preload \\ [])

  def get_by_submission!(%{id: submission_id}, preload) do
    get_by_submission!(submission_id, preload)
  end

  def get_by_submission!(submission_id, preload) do
    from(pool in Pool.Model,
      inner_join: submission in Pool.SubmissionModel,
      on: pool.id == submission.pool_id,
      where: submission.id == ^submission_id,
      preload: ^preload
    )
    |> Repo.one!()
  end

  defp map_string(term) when is_list(term), do: Enum.map(term, &map_string(&1))
  defp map_string(term) when is_atom(term), do: Atom.to_string(term)
  defp map_string(term) when is_binary(term), do: term

  def participant?(%Pool.Model{} = pool, %Account.User{} = user) do
    pool_query(pool, user, [:participant, :tester])
    |> Repo.exists?()
  end

  def participant?(pool_slug, %Account.User{} = user) when is_atom(pool_slug) do
    if pool = get_by_slug(pool_slug) do
      participant?(pool, user)
    else
      false
    end
  end

  def add_participant!(pool, user) do
    if not auth_module().user_has_role?(user, pool, :participant) do
      :ok = auth_module().assign_role(user, pool, :participant)
    end
  end

  def add_to_pool(pool_slug, %Account.User{} = user) when is_atom(pool_slug) do
    case get_by_slug(pool_slug) do
      %Pool.Model{} = pool ->
        add_participant!(pool, user)
        :ok

      nil ->
        raise "Pool #{pool_slug} not found. Run the seed task to create it."
    end
  end

  def add_user_to_panl_pool(%Account.User{} = user) do
    panl_pool = Pool.Assembly.get_or_create_panl()
    add_participant!(panl_pool, user)
    :ok
  end

  def get_by_slug(slug) when is_atom(slug) do
    slug_string = slug |> Atom.to_string()

    from(p in Pool.Model, where: fragment("lower(replace(?, ' ', '_'))", p.name) == ^slug_string)
    |> Repo.one()
  end

  @doc """
  The active pool whose name gives `slug` in the organisation whose identifier
  is `[slug]`, such as the pool "Citizens" in the organisation `["citizens"]`, or
  nil when there isn't exactly one. An archived pool, or a pool in an archived
  organisation, isn't found.

  Unlike `get_by_slug/1`, an owner of another organisation can't make their
  pool match by renaming it: an organisation's identifier is unique and only
  system admins change it.
  """
  def get_by_org_slug(slug) when is_atom(slug) do
    slug_string = Atom.to_string(slug)

    from(p in Pool.Model,
      join: o in assoc(p, :org),
      where: o.identifier == ^[slug_string],
      where: is_nil(o.archived_at),
      where: p.archived == false,
      where: fragment("lower(replace(?, ' ', '_'))", p.name) == ^slug_string
    )
    |> Repo.all()
    |> case do
      [pool] -> pool
      _ -> nil
    end
  end

  def remove_participant(pool, user) do
    auth_module().remove_role!(user, pool, :participant)
  end

  def get_submission!(term, preload \\ [:criteria])

  def get_submission!(id, preload) do
    from(submission in Pool.SubmissionModel, preload: ^preload)
    |> Repo.get!(id)
  end

  def get_or_create_budget(%Pool.Model{currency: %{budget: %{id: _id} = budget}}) do
    budget
  end

  def get_or_create_budget(%Pool.Model{} = pool) do
    Directable.director(pool).create_budget(pool)
  end

  def create!(name, target, currency, org, director) do
    %Pool.Model{}
    |> Pool.Model.change(%{name: name, target: target, director: director})
    |> Ecto.Changeset.put_assoc(:currency, currency)
    |> Ecto.Changeset.put_assoc(:org, org)
    |> Ecto.Changeset.put_assoc(:auth_node, auth_module().prepare_node())
    |> Repo.insert!()
  end

  def update!(%Pool.Model{} = pool, attrs) do
    pool
    |> Pool.Model.change(attrs)
    |> Repo.update!()
  end

  def prepare_submission(%{} = attrs, pool) do
    criteria =
      %Pool.CriteriaModel{}
      |> Pool.CriteriaModel.changeset(%{})

    %Pool.SubmissionModel{}
    |> Pool.SubmissionModel.changeset(attrs)
    |> Ecto.Changeset.put_assoc(:pool, pool)
    |> Ecto.Changeset.put_assoc(:criteria, criteria)
  end

  def copy(%Pool.SubmissionModel{pool: pool, criteria: criteria} = submission) do
    attrs =
      submission
      |> Map.from_struct()
      |> Map.put(:status, :idle)
      |> Map.put(:reward_value, nil)

    criteria_copy =
      %Pool.CriteriaModel{}
      |> Pool.CriteriaModel.changeset(Map.from_struct(criteria))

    %Pool.SubmissionModel{}
    |> Pool.SubmissionModel.changeset(attrs)
    |> Ecto.Changeset.put_assoc(:criteria, criteria_copy)
    |> Ecto.Changeset.put_assoc(:pool, pool)
    |> Repo.insert!()
  end

  def update(%Pool.SubmissionModel{}, %Changeset{} = changeset) do
    Multi.new()
    |> Multi.update(:submission, changeset)
    |> Multi.run(:dispatch, fn _, %{submission: submission} ->
      Signal.Public.dispatch!({:submission, :updated}, %{submission: submission})
      {:ok, true}
    end)
    |> Multi.run(:notify, fn _, %{submission: submission} ->
      notify_when_submitted(submission, changeset)
      {:ok, true}
    end)
    |> Repo.commit()
  end

  def update(%Pool.SubmissionModel{} = submission, attrs) do
    changeset = Pool.SubmissionModel.changeset(submission, attrs)
    __MODULE__.update(submission, changeset)
  end

  def update(%Pool.CriteriaModel{} = _criteria, %Changeset{} = changeset) do
    Multi.new()
    |> Multi.update(:criteria, changeset)
    |> Multi.run(:dispatch, fn _, %{criteria: criteria} ->
      Signal.Public.dispatch!({:criteria, :updated}, %{criteria: criteria})
      {:ok, true}
    end)
    |> Repo.commit()
  end

  def select(nil, _user), do: nil
  def select([], _user), do: nil

  def select(submissions, user) when is_list(submissions) do
    case Enum.find(submissions, &__MODULE__.select(&1, user)) do
      nil -> List.first(submissions)
      submission -> submission
    end
  end

  def select(%Pool.SubmissionModel{criteria: submission_criteria}, user) do
    user_features = Account.Public.get_features(user)
    Pool.CriteriaModel.eligitable?(submission_criteria, user_features)
  end

  def count_eligitable_users(
        %Pool.CriteriaModel{
          genders: genders,
          min_birth_year: min_birth_year,
          max_birth_year: max_birth_year
        },
        include,
        exclude
      ) do
    genders = genders |> to_string_list()

    query_count_users(include, exclude)
    |> optional_where(:gender, genders)
    |> optional_where_birth_year(min_birth_year, max_birth_year)
    |> Repo.one()
  end

  defp query_count_users(include, exclude) do
    from(user in Account.User,
      join: features in assoc(user, :features),
      select: count(user.id),
      where: user.id in ^include,
      where: user.id not in ^exclude
    )
  end

  defp to_string_list(nil), do: []

  defp to_string_list(list) when is_list(list) do
    Enum.map(list, &Atom.to_string(&1))
  end

  defp optional_where(query, type, values)
  defp optional_where(query, _, []), do: query

  defp optional_where(query, field_name, values) do
    where(query, [user, features], field(features, ^field_name) in ^values)
  end

  defp optional_where_birth_year(query, nil, nil), do: query

  defp optional_where_birth_year(query, min_year, nil) do
    where(query, [user, features], field(features, :birth_year) >= ^min_year)
  end

  defp optional_where_birth_year(query, nil, max_year) do
    where(query, [user, features], field(features, :birth_year) <= ^max_year)
  end

  defp optional_where_birth_year(query, min_year, max_year) do
    where(
      query,
      [user, features],
      field(features, :birth_year) >= ^min_year and field(features, :birth_year) <= ^max_year
    )
  end

  def target_achieved?(
        %Pool.Model{target: target},
        %{balance_credit: balance_credit}
      ) do
    balance_credit >= target
  end

  def target_achieved?(_, _), do: false

  def wallet_related?(
        %Pool.Model{currency: %{name: currency_name}},
        %Bookkeeping.AccountModel{identifier: ["wallet", wallet_name, _]}
      ) do
    wallet_name == currency_name
  end

  def wallet_related?(_, _), do: false

  defp notify_when_submitted(
         %Pool.SubmissionModel{pool_id: pool_id} = submission,
         %Ecto.Changeset{} = changeset
       ) do
    if Ecto.Changeset.get_change(changeset, :status) === :submitted do
      for user <- Account.Public.list_pool_admins() do
        NextAction.Public.create_next_action(user, Pool.ReviewSubmission,
          key: "#{pool_id}",
          params: %{id: pool_id}
        )
      end
    end

    submission
  end

  def get_tag(nil) do
    %{text: dgettext("eyra-submission", "status.idle.label"), type: :tertiary}
  end

  def get_tag(%Pool.SubmissionModel{status: status, submitted_at: submitted_at} = submission) do
    case {status, submitted_at} do
      {:idle, nil} ->
        get_tag(nil)

      {:idle, _} ->
        %{text: dgettext("eyra-submission", "status.retracted.label"), type: :delete}

      {:submitted, _} ->
        %{text: dgettext("eyra-submission", "status.submitted.label"), type: :tertiary}

      {:accepted, _} ->
        case published_status(submission) do
          :scheduled ->
            %{
              text: dgettext("eyra-submission", "status.accepted.scheduled.label"),
              type: :tertiary
            }

          :released ->
            %{text: dgettext("eyra-submission", "status.accepted.online.label"), type: :success}

          :closed ->
            %{text: dgettext("eyra-submission", "status.accepted.closed.label"), type: :disabled}
        end

      {:completed, _} ->
        %{text: dgettext("eyra-submission", "status.completed.label"), type: :disabled}
    end
  end

  def published_status(submission) do
    cond do
      Pool.SubmissionModel.schedule_ended?(submission) -> :closed
      Pool.SubmissionModel.completed?(submission) -> :closed
      Pool.SubmissionModel.scheduled?(submission) -> :scheduled
      true -> :released
    end
  end

  def update_pool_participations(user, added_to_pools, deleted_from_pools) do
    Multi.new()
    |> Multi.run(:add, fn _, _ ->
      added_to_pools
      |> update_pools(user, :add)

      {:ok, true}
    end)
    |> Multi.run(:delete, fn _, _ ->
      deleted_from_pools
      |> update_pools(user, :delete)

      {:ok, true}
    end)
    |> Repo.commit()
  end

  defp update_pools([_ | _] = pool_names, user, command) do
    pool_names
    |> get_by_names()
    |> Enum.map(&update_pool(&1, user, command))
  end

  defp update_pools(_, _, _), do: nil

  defp update_pool(pool, user, :add), do: add_participant!(pool, user)
  defp update_pool(pool, user, :delete), do: remove_participant(pool, user)
end

defimpl Mica.Persister, for: Systems.Pool.Model do
  def save(_pool, changeset) do
    case Frameworks.Utility.EctoHelper.update_and_dispatch(changeset, :pool) do
      {:ok, %{pool: pool}} -> {:ok, pool}
      _ -> {:error, changeset}
    end
  end
end
