defmodule Systems.NextAction.Public do
  @moduledoc """
  The NextActions context.
  """
  # This is a macro that imports the Mica module and the public macro from the Mica module.
  use Mica, :public
  use MicaWeb, :verified_routes
  require Logger
  import Ecto.Query, warn: false
  alias Mica.Repo
  alias Systems.Account.User
  alias Frameworks.Signal

  alias Systems.NextAction

  @doc """
  """
  def count_next_actions(%User{} = user) do
    from(na in NextAction.Model, where: na.user_id == ^user.id, select: count("*"))
    |> Repo.one()
  end

  @doc """
  """
  def list_next_actions(%User{} = user) do
    from(na in NextAction.Model, where: na.user_id == ^user.id, limit: 10)
    |> by_priority()
    |> Repo.all()
    |> view_models()
  end

  @doc """
  """
  def next_best_action(%User{} = user) do
    from(na in NextAction.Model, where: na.user_id == ^user.id)
    |> by_priority()
    |> Repo.all()
    |> Enum.find_value(&to_view_model/1)
  end

  @doc """
  """
  def next_best_action!(%User{} = user) do
    list_next_actions(user)
    |> List.first()
  end

  @doc """
  Returns the next action for a specific key.
  """
  def next_best_action_for_key(%User{id: user_id}, key) do
    from(na in NextAction.Model, where: na.user_id == ^user_id and na.key == ^key, limit: 1)
    |> by_priority()
    |> Repo.one()
    |> to_view_model()
  end

  @doc """
  Returns the top next action for a user, scoped to a specific action module
  and a set of key values (typically ids of the scoping object — assignments
  in a project, pools in an org, etc.). Returns `nil` when nothing matches.
  """
  def next_best_action_for_scope(%User{id: user_id}, action, scope_ids)
      when is_atom(action) and is_list(scope_ids) do
    action_string = to_string(action)
    keys = Enum.map(scope_ids, &to_string/1)

    from(na in NextAction.Model,
      where: na.user_id == ^user_id and na.action == ^action_string and na.key in ^keys,
      limit: 1
    )
    |> by_priority()
    |> Repo.one()
    |> to_view_model()
  end

  @doc """
  Lists all next actions of a specific type for a user.
  """
  def list_next_actions_by_type(%User{id: user_id}, action_type) when is_atom(action_type) do
    action_string = to_string(action_type)

    from(na in NextAction.Model,
      where: na.user_id == ^user_id and na.action == ^action_string,
      limit: 10
    )
    |> by_priority()
    |> Repo.all()
    |> view_models()
  end

  @doc """
  Creates a next action for the audience.

  Options:
    * `:key` - distinguishes several next actions of the same type for one user
    * `:params` - passed to the action's `to_view_model/2`
    * `:priority` - `:high`, `:normal` (default) or `:low`; lists show higher
      priorities first. Creating an existing next action again increases its
      count and only changes its priority when `:priority` is given. Leave the
      option out instead of passing `nil`, which the changeset refuses.
  """
  def create_next_action(audience, action, opts \\ [])

  def create_next_action([_ | _] = users, action, opts) when is_atom(action) do
    Enum.map(users, &create_next_action(&1, action, opts))
  end

  def create_next_action(%User{} = user, action, opts) when is_atom(action) do
    key = Keyword.get(opts, :key)
    priority_attrs = Map.new(Keyword.take(opts, [:priority]))

    %NextAction.Model{}
    |> NextAction.Model.changeset(
      Map.merge(
        %{
          user: user,
          action: Atom.to_string(action),
          key: key,
          params: Keyword.get(opts, :params)
        },
        priority_attrs
      )
    )
    |> Repo.insert!(
      on_conflict: [inc: [count: 1], set: Map.to_list(priority_attrs)],
      conflict_target: {:unsafe_fragment, conflict_target_fragment(key)}
    )
    |> tap(
      &Signal.Public.dispatch!({:next_action, :created}, %{
        action_type: action,
        user: user,
        action: &1,
        key: key
      })
    )
  end

  @batch_size 1_000

  @doc """
  Creates the same next action for every user in `user_ids` with batched
  inserts, for audiences too large for `create_next_action/3`. Takes the same
  options. Users who already have it get its count increased, as with
  `create_next_action/3`.

  No `{:next_action, :created}` signal is sent: open pages and menu counters
  show the new next actions on their next load. Returns the number of rows
  inserted or updated.
  """
  def create_next_actions(user_ids, action, opts \\ [])
      when is_list(user_ids) and is_atom(action) do
    key = Keyword.get(opts, :key)
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
    priority_attrs = Keyword.take(opts, [:priority])

    row = %{
      action: Atom.to_string(action),
      key: key,
      params: Keyword.get(opts, :params),
      count: 1,
      priority: Keyword.get(opts, :priority, :normal),
      inserted_at: now,
      updated_at: now
    }

    user_ids
    |> Enum.uniq()
    |> Enum.chunk_every(@batch_size)
    |> Enum.reduce(0, fn chunk, total ->
      rows = Enum.map(chunk, &Map.put(row, :user_id, &1))

      {count, _} =
        Repo.insert_all(NextAction.Model, rows,
          on_conflict: [inc: [count: 1], set: [updated_at: now] ++ priority_attrs],
          conflict_target: {:unsafe_fragment, conflict_target_fragment(key)}
        )

      total + count
    end)
  end

  defp conflict_target_fragment(nil), do: "(user_id,action) WHERE key is NULL"
  defp conflict_target_fragment(_key), do: "(user_id,action,key) WHERE key is not NULL"

  @doc """
  Clears the next action of type `action` of the audience.

  Options:
    * `:key` - the key it was created with
    * `:params` - only a next action whose params hold these values, or don't
      hold such a param at all (one stored before it was). Clears nothing that
      was created again for something else in the meantime.
  """
  def clear_next_action(audience, action, opts \\ [])

  def clear_next_action([_ | _] = users, action, opts) do
    Enum.map(users, &clear_next_action(&1, action, opts))
  end

  def clear_next_action(user, action, opts) do
    key = Keyword.get(opts, :key)
    action_string = to_string(action)

    from(na in NextAction.Model, where: na.user_id == ^user.id and na.action == ^action_string)
    |> where_key_is(key)
    |> where_params(Keyword.get(opts, :params, %{}))
    |> Repo.delete_all()
    |> tap(fn _ ->
      Signal.Public.dispatch!({:next_action, :cleared}, %{
        user: user,
        action_type: action,
        key: key
      })
    end)
  end

  @doc """
  Gives every user's next action of type `action` with `:key` the
  `:priority`, so lists order it anew. Returns how many changed.
  """
  def update_priority(action, opts) when is_atom(action) do
    action_string = to_string(action)
    priority = Keyword.fetch!(opts, :priority)
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    {count, _} =
      from(na in NextAction.Model,
        where: na.action == ^action_string and na.priority != ^priority
      )
      |> where_key_is(Keyword.get(opts, :key))
      |> Repo.update_all(set: [priority: priority, updated_at: now])

    count
  end

  @doc """
  Clears the next action of type `action` for every user who has it, as
  `clear_next_action/3` does for one user. Takes the same options.
  """
  def clear_next_action_for_all(action, opts \\ []) when is_atom(action) do
    action_string = to_string(action)

    from(na in NextAction.Model,
      join: user in assoc(na, :user),
      where: na.action == ^action_string,
      distinct: true,
      select: user
    )
    |> where_key_is(Keyword.get(opts, :key))
    |> where_params(Keyword.get(opts, :params, %{}))
    |> Repo.all()
    |> Enum.each(&clear_next_action(&1, action, opts))
  end

  defp by_priority(query) do
    from(na in query,
      order_by: [desc: na.priority, desc: na.inserted_at, asc: na.action, asc: na.key]
    )
  end

  defp where_key_is(query, nil), do: from(na in query, where: is_nil(na.key))
  defp where_key_is(query, key), do: from(na in query, where: na.key == ^key)

  # A row whose params hold each value, or don't hold that param at all (a row
  # stored before the param was).
  defp where_params(query, params) do
    Enum.reduce(params, query, fn {name, value}, query ->
      value = to_string(value)

      from(na in query,
        where: fragment("coalesce(? ->> ?, ?) = ?", na.params, ^name, ^value, ^value)
      )
    end)
  end

  defp view_models(next_actions), do: Enum.flat_map(next_actions, &List.wrap(to_view_model(&1)))

  @doc """
  Opens `user`'s next action of type `action` (its stored name) with `key`:
  clears it and returns `{:ok, to}` with where its button leads. `:error` when
  `user` has no such next action.
  """
  def open_next_action(user, action, key) do
    with {:ok, action_type, to} <- target(user, action, key) do
      clear_next_action(user, action_type, key: key)
      {:ok, to}
    end
  end

  @doc """
  Where the button of `user`'s next action of type `action` with `key` leads,
  without clearing it: `{:ok, to}`, or `:error` when `user` has no such next
  action. For a GET of `/todo/open`, such as the button opened in a new tab:
  only a click (the POST) clears it.
  """
  def next_action_target(user, action, key) do
    with {:ok, _action_type, to} <- target(user, action, key), do: {:ok, to}
  end

  defp target(%User{id: user_id}, action, key) do
    from(na in NextAction.Model, where: na.user_id == ^user_id and na.action == ^action)
    |> where_key_is(key)
    |> Repo.one()
    |> to_view_model()
    |> case do
      %{action_type: action_type, cta_action: %{type: :redirect, to: to}} ->
        {:ok, action_type, to}

      _ ->
        :error
    end
  end

  @doc """
  The view model of a stored next action, or `nil`. A next action whose type
  this release doesn't have (stored by a later release, before a rollback or
  during a rolling deploy) is `nil` too, so lists leave it out instead of
  failing. It holds its type (`action_type`) and `key`, for `open_action/1`.
  """
  def to_view_model(nil), do: nil

  def to_view_model(%NextAction.Model{action: action, key: key, count: count, params: params}) do
    case action_type(action) do
      {:ok, action_type} ->
        action_type.to_view_model(count, params)
        |> Map.merge(%{action_type: action_type, key: key})

      :error ->
        Logger.warning("[NextAction] skipped next action of unknown type #{action}")
        nil
    end
  end

  @doc """
  The action of the button of a next action's view model (`to_view_model/1`)
  on a web page: a click POSTs to `/todo/open`, which clears the next action
  (`open_next_action/3`) and then leads where the button of its type leads
  (`cta_action`). It carries that path too (`to`), so a second click, after
  the first cleared the next action, still leads there. A button of its type
  that already POSTs, such as a notification's (`Notify.Public.open_action/2`),
  clears it itself and is returned as it is, as is the button of a map that
  isn't a next action.
  """
  def open_action(%{cta_action: %{type: :redirect}, action_type: action_type} = view_model)
      when is_atom(action_type) and not is_nil(action_type),
      do: %{type: :http_post, to: ~m"/todo/open?#{open_params(view_model)}"}

  def open_action(%{cta_action: cta_action}), do: cta_action

  defp open_params(%{action_type: action_type, key: key, cta_action: %{to: to}}) do
    [action: to_string(action_type), key: key, to: to]
    |> Enum.reject(fn {_name, value} -> is_nil(value) end)
  end

  defp action_type(action) do
    action_type = String.to_existing_atom(action)

    if Code.ensure_loaded?(action_type) and function_exported?(action_type, :to_view_model, 2),
      do: {:ok, action_type},
      else: :error
  rescue
    ArgumentError -> :error
  end
end
