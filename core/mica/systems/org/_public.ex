defmodule Systems.Org.Public do
  use Mica, :public
  import Ecto.Query, warn: false

  alias Mica.Repo
  alias Systems.Account.User
  alias Ecto.Multi

  use Systems.{
    Org.Internals
  }

  alias Systems.{
    Admin,
    Content,
    NextAction,
    Org
  }

  def get_node([_ | _] = identifier, preload \\ []) do
    from(node in Node,
      where: node.identifier == ^identifier,
      preload: ^preload
    )
    |> Repo.one()
  end

  def get_node!(id, preload \\ [])

  def get_node!([_ | _] = identifier, preload) do
    from(node in Node,
      where: node.identifier == ^identifier,
      preload: ^preload
    )
    |> Repo.one!()
  end

  def get_node!(id, preload) do
    from(node in Node, preload: ^preload)
    |> Repo.get!(id)
  end

  def create_node!(identifier, short_name, full_name) do
    case create_node(identifier, short_name, full_name) do
      {:ok, %{org: org}} -> org
      _ -> nil
    end
  end

  def create_node(identifier, short_name, full_name) do
    Multi.new()
    |> Multi.run(:short_name, fn _, _ ->
      {:ok, %{bundle: bundle}} = Content.Public.create_text_bundle(short_name)
      {:ok, bundle}
    end)
    |> Multi.run(:full_name, fn _, _ ->
      {:ok, %{bundle: bundle}} = Content.Public.create_text_bundle(full_name)
      {:ok, bundle}
    end)
    |> Multi.run(:auth_node, fn _, _ ->
      {:ok, auth_module().prepare_node() |> Repo.insert!()}
    end)
    |> Multi.run(:org, fn _,
                          %{short_name: short_name, full_name: full_name, auth_node: auth_node} ->
      {
        :ok,
        %{
          identifier: identifier,
          short_name_bundle: short_name,
          full_name_bundle: full_name,
          auth_node: auth_node
        }
        |> Org.Public.create_node!()
      }
    end)
    |> Repo.commit()
  end

  def create_node!(%{} = attrs) do
    {short_name_bundle, attrs} = Map.pop(attrs, :short_name_bundle, nil)
    {full_name_bundle, attrs} = Map.pop(attrs, :full_name_bundle, nil)
    {auth_node, attrs} = Map.pop(attrs, :auth_node, nil)

    Node.create(attrs, short_name_bundle, full_name_bundle, auth_node)
    |> Repo.insert!()
  end

  def get_link(%Node{id: from_id}, %Node{id: to_id}, preload \\ []) do
    from(link in Link,
      where: link.from_id == ^from_id,
      where: link.to_id == ^to_id,
      preload: ^preload
    )
    |> Repo.one()
  end

  def create_link!(%Node{} = from, %Node{} = to) do
    %Link{}
    |> Link.changeset(%{})
    |> Ecto.Changeset.put_assoc(:from, from)
    |> Ecto.Changeset.put_assoc(:to, to)
    |> Repo.insert!()
  end

  def add_user([_ | _] = identifier, %User{} = user) do
    get_node!(identifier)
    |> add_user(user)
  end

  def add_user(%Node{} = node, %User{} = user) do
    %UserAssociation{}
    |> UserAssociation.changeset(node, user)
    |> Repo.insert!(
      on_conflict: :nothing,
      conflict_target: [:org_id, :user_id]
    )
  end

  def delete_user([_ | _] = identifier, %User{} = user) do
    get_node!(identifier)
    |> delete_user(user)
  end

  def delete_user(%Node{} = node, %User{} = user) do
    from(ua in UserAssociation,
      where: ua.org_id == ^node.id,
      where: ua.user_id == ^user.id
    )
    |> Repo.delete_all()
  end

  def list_nodes(preload) do
    list_nodes_query(preload)
    |> exclude_archived()
    |> Repo.all()
  end

  def list_nodes(%User{} = user, preload) do
    list_nodes_query(user, preload)
    |> exclude_archived()
    |> Repo.all()
  end

  def list_nodes(identifier_template, preload) when is_list(identifier_template) do
    list_nodes_query(identifier_template, preload)
    |> exclude_archived()
    |> Repo.all()
  end

  @doc """
  Lists all nodes including archived ones. Use sparingly.
  """
  def list_all_nodes(preload) do
    list_nodes_query(preload)
    |> Repo.all()
  end

  defp list_nodes_query(preload) do
    from(node in Node)
    |> query_preload(preload)
  end

  defp list_nodes_query(identifier_template, preload) when is_list(identifier_template) do
    from(node in Node,
      where: fragment("?::text[] @> ?", node.identifier, ^identifier_template)
    )
    |> query_preload(preload)
  end

  defp list_nodes_query(%User{} = user, preload) do
    from(node in Node,
      inner_join: ua in UserAssociation,
      on: ua.org_id == node.id,
      inner_join: u in User,
      on: u.id == ua.user_id,
      where: u.id == ^user.id
    )
    |> query_preload(preload)
  end

  defp query_preload(query, preload) when is_list(preload) do
    from(node in query, preload: ^preload)
  end

  defp query_preload(query, _), do: query_preload(query, [])

  defp exclude_archived(query) do
    from(node in query, where: is_nil(node.archived_at))
  end

  @doc """
  Lists only archived organisation nodes.
  """
  def list_archived_nodes(preload) do
    list_nodes_query(preload)
    |> only_archived()
    |> Repo.all()
  end

  defp only_archived(query) do
    from(node in query, where: not is_nil(node.archived_at))
  end

  @doc """
  Archives an organisation node and clears its AddDomainMembers NextAction
  for everyone who has it: an archived organisation takes no new members.
  """
  def archive(%Node{} = node) do
    result =
      node
      |> Node.archive_changeset()
      |> Repo.update()

    case result do
      {:ok, archived_node} ->
        NextAction.Public.clear_next_action_for_all(
          Org.NextActions.AddDomainMembers,
          key: "org:#{archived_node.id}"
        )

        Frameworks.Signal.Public.dispatch!({:org_node, :archived}, %{
          org_node: archived_node,
          from_pid: self()
        })

        {:ok, archived_node}

      error ->
        error
    end
  end

  @doc """
  Restores an archived organisation node and syncs the AddDomainMembers
  NextAction of its owners. System admins get theirs on their next admin visit
  (`sync_all_domain_match_next_actions/1`).
  """
  def restore(%Node{} = node) do
    result =
      node
      |> Node.restore_changeset()
      |> Repo.update()

    case result do
      {:ok, restored_node} ->
        full_node = get_node!(restored_node.id, Node.preload_graph(:full))
        Enum.each(list_owners(full_node), &sync_domain_match_next_action(full_node, &1))

        Frameworks.Signal.Public.dispatch!({:org_node, :restored}, %{
          org_node: restored_node,
          from_pid: self()
        })

        {:ok, restored_node}

      error ->
        error
    end
  end

  # Owner role management

  @doc """
  Assigns the :owner role to a user for the given organisation and
  immediately syncs the AddDomainMembers NextAction so the new owner
  sees outstanding domain-matched users on their next admin visit
  without waiting for a registration event.
  """
  def assign_owner(%Node{id: org_id} = org, %User{} = user) do
    :ok = auth_module().assign_role(user, org, :owner)

    org_id
    |> get_node!(Node.preload_graph(:full))
    |> sync_domain_match_next_action(user)

    :ok
  end

  @doc """
  Revokes the :owner role from a user for the given organisation and
  clears their AddDomainMembers NextAction for this org, since they
  are no longer responsible for adding domain-matched members here.
  """
  def revoke_owner(%Node{id: org_id} = org, %User{} = user) do
    auth_module().remove_role!(user, org, :owner)
    clear_domain_match_next_action(org_id, user)
    :ok
  end

  @doc """
  Lists all users with the :owner role for the given organisation.
  """
  def list_owners(%Node{auth_node_id: nil}), do: []

  def list_owners(%Node{} = org) do
    auth_module().list_principals(org)
    |> Enum.filter(fn %{roles: roles} -> :owner in roles end)
    |> Enum.map(fn %{id: user_id} -> Repo.get(User, user_id) end)
    |> Enum.reject(&is_nil/1)
  end

  @doc """
  Lists all organisations where the user has the :owner role.
  """
  def list_orgs(%User{} = user, preload \\ []) do
    node_ids = auth_module().query_node_ids(role: :owner, principal: user)

    from(node in Node,
      where: node.auth_node_id in subquery(node_ids),
      preload: ^preload
    )
    |> Repo.all()
  end

  @doc """
  Checks if the user owns any organisations.
  """
  def owns_any?(%User{id: nil}), do: false

  def owns_any?(%User{} = user) do
    node_ids = auth_module().query_node_ids(role: :owner, principal: user)

    from(node in Node,
      where: node.auth_node_id in subquery(node_ids)
    )
    |> Repo.exists?()
  end

  def owns_any?(_), do: false

  @doc """
  Finds platform users whose email matches org domains but aren't already members.
  Returns users that could be suggested for membership based on email domain matching.
  """
  def find_domain_matched_users(nil, _current_members), do: []
  def find_domain_matched_users([], _current_members), do: []

  def find_domain_matched_users(domains, current_members) when is_list(domains) do
    current_member_ids = Enum.map(current_members, & &1.id)
    domain_patterns = Enum.map(domains, &"%@#{escape_like(&1)}")

    from(user in User,
      where: fragment("? ILIKE ANY(?)", user.email, ^domain_patterns),
      where: user.id not in ^current_member_ids
    )
    |> Repo.all()
  end

  # A domain is matched literally: `%`, `_` and `\` are wildcards or the
  # escape character in a LIKE pattern.
  defp escape_like(text), do: String.replace(text, ["\\", "%", "_"], &"\\#{&1}")

  # Member role management (Option C pattern - auth roles as source of truth)

  @doc """
  Lists all users with the :member role for the given organisation.
  Auth roles are the source of truth for membership (Option C pattern).
  """
  def list_members(%Node{auth_node_id: nil}), do: []

  def list_members(%Node{} = org) do
    auth_module().list_principals(org)
    |> Enum.filter(fn %{roles: roles} -> :member in roles end)
    |> Enum.map(fn %{id: user_id} -> Repo.get(User, user_id) end)
    |> Enum.reject(&is_nil/1)
  end

  @doc """
  The members of the organisation as `%{user: user, added_at: added_at,
  added_by: user | nil}` maps, with their profiles preloaded.

  `added_at` is the moment the `:member` role was granted on the org's
  auth_node. `added_by` comes from the member's current
  `Org.MembershipModel`; it is `nil` for members added before memberships
  were recorded, or added by no one in particular (a seed, a script).
  """
  def list_memberships(%Node{auth_node_id: nil}), do: []

  def list_memberships(%Node{id: org_id, auth_node_id: auth_node_id}) do
    from(ra in Mica.Authorization.RoleAssignment,
      join: u in User,
      on: u.id == ra.principal_id,
      left_join: m in Org.MembershipModel,
      on: m.org_id == ^org_id and m.user_id == u.id and is_nil(m.removed_at),
      left_join: by in User,
      on: by.id == m.added_by_id,
      where: ra.node_id == ^auth_node_id and ra.role == :member,
      select: %{user: u, added_at: ra.inserted_at, added_by: by}
    )
    |> Repo.all()
    |> preload_profiles()
  end

  defp preload_profiles(memberships) do
    users = Enum.flat_map(memberships, &[&1.user, &1.added_by]) |> Enum.reject(&is_nil/1)
    profiles_by_id = users |> Repo.preload(:profile) |> Map.new(&{&1.id, &1.profile})

    with_profile = fn
      nil -> nil
      user -> %{user | profile: Map.get(profiles_by_id, user.id)}
    end

    Enum.map(memberships, fn membership ->
      %{
        membership
        | user: with_profile.(membership.user),
          added_by: with_profile.(membership.added_by)
      }
    end)
  end

  @doc """
  Assigns the :member role to a user for the given organisation and records
  who added them (`Org.MembershipModel`). Adding a member twice changes nothing.
  Auth roles are the source of truth for membership (Option C pattern): a
  membership record left open after the role was removed some other way (older
  code during a rolling deploy, a rollback) is closed before the new one starts.
  Dispatches `{:org_member, :added}` once committed.
  """
  def add_member(%Node{} = org, %User{} = user, added_by \\ nil) do
    if member?(org, user) do
      :ok
    else
      Multi.new()
      |> Multi.run(:role, fn _, _ ->
        {auth_module().assign_role(user, org, :member), nil}
      end)
      |> Multi.update_all(:stale_membership, current_membership_query(org, user),
        set: [removed_at: DateTime.utc_now() |> DateTime.truncate(:second)]
      )
      |> Multi.insert(:membership, Org.MembershipModel.add_changeset(org, user, added_by))
      |> dispatch_after_commit({:org_member, :added}, org, user)
      |> Repo.commit()
      |> case do
        {:ok, _} -> :ok
        {:error, _, _, _} -> :error
      end
    end
  end

  @doc """
  Revokes the :member role from a user for the given organisation and records
  who removed them and when on the current `Org.MembershipModel`.
  Auth roles are the source of truth for membership (Option C pattern).
  Dispatches `{:org_member, :removed}` once committed.
  """
  def remove_member(%Node{} = org, %User{} = user, removed_by \\ nil) do
    Multi.new()
    |> Multi.run(:role, fn _, _ ->
      {:ok, auth_module().remove_role!(user, org, :member)}
    end)
    |> Multi.run(:membership, fn _, _ ->
      current_membership_query(org, user)
      |> Repo.one()
      |> case do
        nil ->
          {:ok, nil}

        membership ->
          membership |> Org.MembershipModel.remove_changeset(removed_by) |> Repo.update()
      end
    end)
    |> dispatch_after_commit({:org_member, :removed}, org, user)
    |> Repo.commit()
    |> case do
      {:ok, %{role: role}} -> role
      {:error, _, _, _} -> :error
    end
  end

  # Pages that read the membership again on this signal must see the change,
  # so it goes only once the change has committed.
  defp dispatch_after_commit(multi, signal, org, user) do
    Multi.run(multi, :dispatch_after_commit, fn _, _ ->
      Repo.after_commit(fn ->
        Frameworks.Signal.Public.dispatch!(signal, %{org_node: org, user: user})
      end)

      {:ok, nil}
    end)
  end

  defp current_membership_query(%Node{id: org_id}, %User{id: user_id}) do
    from(m in Org.MembershipModel,
      where: m.org_id == ^org_id and m.user_id == ^user_id and is_nil(m.removed_at)
    )
  end

  @doc """
  Checks if a user is a member of the given organisation: has its `:member` role, in one
  query.
  """
  def member?(%Node{auth_node_id: nil}, %User{}), do: false

  def member?(%Node{} = org, %User{} = user) do
    auth_module().query_role_assignment(user, org, :member) |> Repo.exists?()
  end

  # Research institutes

  @doc """
  Marks the organisation as a research institute, or removes the mark, and
  records who did it and when. Only system admins may; anyone else gets
  `{:error, :forbidden}`.
  """
  def mark_research_institute(%Node{} = org, research_institute?, %User{} = by)
      when is_boolean(research_institute?) do
    if Admin.Public.admin?(by) do
      org
      |> Node.research_institute_changeset(research_institute?, by)
      |> Repo.update()
      |> case do
        {:ok, org} ->
          org = Repo.preload(org, [research_institute_by: [:profile]], force: true)

          Frameworks.Signal.Public.dispatch!({:org_node, :updated}, %{
            org_node: org,
            from_pid: self()
          })

          {:ok, org}

        error ->
          error
      end
    else
      {:error, :forbidden}
    end
  end

  @doc """
  The research institutes the user is a member of: organisations with the
  research-institute mark, not archived, on which the user has the `:member`
  role. Owners who aren't members aren't counted.
  """
  def list_research_institutes(%User{} = user, preload \\ []) do
    node_ids = auth_module().query_node_ids(role: :member, principal: user)

    from(node in Node,
      where: node.auth_node_id in subquery(node_ids),
      where: not is_nil(node.research_institute_at),
      preload: ^preload
    )
    |> exclude_archived()
    |> Repo.all()
  end

  @doc """
  The user's oldest current membership (`Org.MembershipModel`) of a research
  institute, counted as `list_research_institutes/2` does, or `nil` when the
  user is a member of none.
  """
  def get_research_institute_membership(%User{id: user_id} = user) do
    node_ids = auth_module().query_node_ids(role: :member, principal: user)

    from(membership in Org.MembershipModel,
      join: node in Node,
      on: node.id == membership.org_id,
      where: membership.user_id == ^user_id and is_nil(membership.removed_at),
      where: node.auth_node_id in subquery(node_ids),
      where: not is_nil(node.research_institute_at) and is_nil(node.archived_at),
      order_by: [asc: membership.inserted_at, asc: membership.id],
      limit: 1
    )
    |> Repo.one()
  end

  # NextAction sync for domain-matched users

  defp format_domains(domains), do: Enum.join(domains, ", ")

  @doc """
  Syncs the NextAction for domain-matched users.
  Creates the action if domain-matched users exist and the organisation isn't
  archived, clears it otherwise.
  """
  def sync_domain_match_next_action(
        %Node{id: org_id, domains: domains, short_name_bundle: short_name_bundle} = node,
        %User{} = user,
        locale \\ :en
      ) do
    members = list_members(node)
    owners = list_owners(node)

    if not archived_now?(org_id) and find_domain_matched_users(domains, members ++ owners) != [] do
      org_name = Content.TextBundleModel.text(short_name_bundle, locale)
      domains_text = format_domains(domains)

      NextAction.Public.create_next_action(
        user,
        Org.NextActions.AddDomainMembers,
        key: "org:#{org_id}",
        params: %{org_id: org_id, org_name: org_name, domains: domains_text}
      )
    else
      NextAction.Public.clear_next_action(
        user,
        Org.NextActions.AddDomainMembers,
        key: "org:#{org_id}"
      )
    end
  end

  # The caller's node can be older than the organisation's archiving, such as
  # the one an open Members tab loaded, so the database decides.
  defp archived_now?(org_id) do
    from(node in Node, where: node.id == ^org_id)
    |> only_archived()
    |> Repo.exists?()
  end

  @doc """
  Clears the AddDomainMembers NextAction for a user on a given org.
  Used when revoking the :owner role so the action disappears
  immediately instead of lingering until the next sync pass.
  """
  def clear_domain_match_next_action(org_id, %User{} = user) do
    NextAction.Public.clear_next_action(
      user,
      Org.NextActions.AddDomainMembers,
      key: "org:#{org_id}"
    )
  end

  @doc """
  Syncs NextActions for all org owners when a new user registers.
  Finds orgs whose domains match the user's email and notifies their owners.
  """
  def sync_next_actions_for_new_user(%User{email: email}) do
    user_domain = extract_domain(email)

    list_nodes(Node.preload_graph(:full))
    |> Enum.filter(&domain_matches?(&1.domains, user_domain))
    |> Enum.each(fn org ->
      owners = list_owners(org)
      Enum.each(owners, &sync_domain_match_next_action(org, &1))
    end)
  end

  defp extract_domain(nil), do: nil

  defp extract_domain(email) when is_binary(email) do
    case String.split(email, "@") do
      [_, domain] -> String.downcase(domain)
      _ -> nil
    end
  end

  defp domain_matches?(nil, _user_domain), do: false
  defp domain_matches?([], _user_domain), do: false
  defp domain_matches?(_domains, nil), do: false

  defp domain_matches?(domains, user_domain) do
    Enum.any?(domains, &(String.downcase(&1) == user_domain))
  end

  @doc """
  Returns true when the user is allowed to manage the given organisation
  (members, settings, domain-matched actions). Mirrors the access rule
  used by the UI: system admins can manage any org; org owners can
  manage their own.

  Use this at event-handler boundaries to defend against stale LiveView
  sessions where a user's role was revoked while the page was still open.
  """
  def can_manage?(%Node{} = org, %User{} = user) do
    Admin.Public.admin?(user) or user.id in Enum.map(list_owners(org), & &1.id)
  end

  def can_manage?(_, _), do: false

  @doc """
  Syncs NextActions for a specific user across relevant orgs.
  For system admins: syncs all orgs.
  For org owners: syncs only orgs they own.
  Used as a fallback when opening admin pages.
  """
  def sync_all_domain_match_next_actions(%User{} = user) do
    is_admin? = Admin.Public.admin?(user)

    list_nodes(Node.preload_graph(:full))
    |> filter_orgs_for_user(user, is_admin?)
    |> Enum.each(&sync_domain_match_next_action(&1, user))
  end

  defp filter_orgs_for_user(orgs, _user, true), do: orgs

  defp filter_orgs_for_user(orgs, user, false) do
    Enum.filter(orgs, fn org -> user in list_owners(org) end)
  end
end

defimpl Mica.Persister, for: Systems.Org.NodeModel do
  def save(_node, changeset) do
    case Frameworks.Utility.EctoHelper.update_and_dispatch(changeset, :org_node) do
      {:ok, %{org_node: org_node}} -> {:ok, org_node}
      _ -> {:error, changeset}
    end
  end
end
