defmodule Mica.Repo do
  use Ecto.Repo,
    otp_app: :mica,
    adapter: Ecto.Adapters.Postgres,
    types: GreenLight.Postgres.Types

  import Ecto.Query, warn: false
  alias Ecto.Multi
  alias Systems.Observatory

  require Logger

  @after_commit_key :mica_repo_after_commit

  defoverridable preload: 2, preload: 3

  @doc """
  `Ecto.Repo.preload/3`, plus the tools of tool refs: a `tool:` entry under a
  `Systems.Workflow.ToolRefModel` in the graph (`ToolRefModel.preload_graph/1`)
  is loaded through the registry, `Mica.Tools.preload/3`, after Ecto's preload,
  and `force: true` reloads it as it does an association.
  Only this function knows that entry, so a tool is preloaded here and not in a
  query's `preload:`, where Ecto rejects it.
  """
  def preload(structs, preloads, opts \\ []) do
    case schema_of(structs) do
      nil ->
        super(structs, preloads, opts)

      schema ->
        case Mica.Tools.split_preloads(schema, preloads) do
          {preloads, nil} ->
            super(structs, preloads, opts)

          {preloads, depth} ->
            structs
            |> super(preloads, opts)
            |> Mica.Tools.preload(depth, Keyword.take(opts, [:force]))
        end
    end
  end

  defp schema_of(%schema{}), do: schema
  defp schema_of([%schema{} | _]), do: schema
  defp schema_of(_), do: nil

  def multi_update(multi, name, changeset) do
    multi
    |> multi_update_guard(name, changeset.data)
    |> Multi.update(name, changeset)
  end

  def multi_update_guard(multi, name, model) do
    Multi.run(multi, "#{name}_up_to_date?", fn repo, _ ->
      if up_to_date?(repo, model) do
        {:ok, true}
      else
        message =
          "#{name |> to_string() |> String.capitalize()} is not up to date, preventing database change"

        Logger.warning(message)
        {:error, message}
      end
    end)
  end

  defp up_to_date?(repo, %schema{id: id, updated_at: updated_at}) do
    from(e in schema, where: e.id == ^id and e.updated_at == ^updated_at)
    |> repo.exists?()
  end

  @doc """
  Checks if a model is orphaned by checking if it has any associations with other models.
  The model is considered orphaned if it has no associations with other models.

  ## Options
  - `ignore`: A list of modules to ignore when checking for associations.
  Generally, this is a list of association/link tables
  - `schemas`: The schemas to check, by default those of every application in
  the composition (`Mica.SaaS.schemas/0`)

  ## Example
  ```elixir
  Repo.orphan?(%Next.Systems.Annotation.Model{id: 1}, ignore: [Next.Systems.Annotation.Assoc])
  ```
  """
  def orphan?(%module_under_inspection{id: model_id}, opts \\ []) do
    ignore_modules = Keyword.get(opts, :ignore, [])

    opts
    |> Keyword.get_lazy(:schemas, &Mica.SaaS.schemas/0)
    |> Enum.reject(&(&1 in ignore_modules))
    |> map_associations()
    |> map_belongs_to_fields(module_under_inspection)
    |> create_queries(model_id)
    |> run_queries()
  end

  defp map_associations(modules) do
    Enum.map(modules, fn module ->
      {module, module.__schema__(:associations)}
    end)
  end

  defp map_belongs_to_fields(module_associations, module_under_inspection) do
    Enum.reduce(module_associations, [], fn {module, associations}, acc ->
      acc ++
        case find_belongs_to_fields(module, associations, module_under_inspection) do
          [] -> []
          fields -> Enum.map(fields, &{module, &1})
        end
    end)
  end

  defp find_belongs_to_fields(module, associations, module_under_inspection) do
    associations
    |> Enum.map(&module.__schema__(:association, &1))
    |> Enum.filter(
      &match?(%{__struct__: Ecto.Association.BelongsTo, related: ^module_under_inspection}, &1)
    )
    |> Enum.map(fn %{field: field} ->
      field
    end)
  end

  defp run_queries(queries) do
    Enum.reduce(queries, true, fn query, acc ->
      acc && !exists?(query)
    end)
  end

  defp create_queries(module_fields, model_id) do
    Enum.map(module_fields, fn {module, field} ->
      create_query(module, field, model_id)
    end)
  end

  defp create_query(module, field, model_id)
       when is_atom(module) and is_atom(field) and is_integer(model_id) do
    field_id = String.to_existing_atom("#{field}_id")
    from(e in module, where: field(e, ^field_id) == ^model_id)
  end

  @doc """
  Executes a Multi transaction and dispatches collected Observatory updates after commit.

  This ensures that any Observatory updates collected during the transaction
  are only dispatched if the transaction succeeds. If the transaction fails,
  collected updates are cleared without being dispatched.

  This is useful when you have signal handlers that collect Observatory updates
  and you want to ensure they are only dispatched after the database changes
  are committed.

  Functions registered with `after_commit/1` during the transaction run the
  same way: after it commits, never after a rollback.

  ## Examples

      Multi.new()
      |> Multi.update(:model, changeset)
      |> Signal.Public.multi_dispatch({:model, :updated})
      |> Repo.commit()

      # With options passed to transaction
      Multi.new()
      |> Multi.insert(:model, changeset)
      |> Repo.commit(returning: true)

  ## Options

  All options are passed through to `Repo.transaction/2`. Common options:
    - `:returning` - Whether to return the result of the transaction (default: true)
    - `:timeout` - Transaction timeout in milliseconds
    - `:pool_timeout` - Time to wait for a database connection

  ## Returns

    - `{:ok, result}` - Transaction succeeded and updates were dispatched
    - `{:error, operation, failed_value, changes_so_far}` - Transaction failed
  """
  @spec commit(Ecto.Multi.t(), Keyword.t()) ::
          {:ok, any()} | {:error, any()} | Ecto.Multi.failure()
  def commit(multi, opts \\ []) do
    pending = Process.put(@after_commit_key, []) || []

    try do
      commit_transaction(multi, opts)
    catch
      kind, reason ->
        Process.put(@after_commit_key, pending)
        :erlang.raise(kind, reason, __STACKTRACE__)
    else
      {:ok, _} = result ->
        run_after_commit(pending)
        result

      error ->
        Process.put(@after_commit_key, pending)
        error
    end
  end

  @doc """
  Runs `fun` once the outermost `commit/2` of this process has committed.

  Call it from a step of the Multi, so it is only registered when that step runs.
  A rollback drops it. A `commit/2` nested in another transaction hands its
  functions to the outer one, so they run only when the outer one commits too.
  """
  def after_commit(fun) when is_function(fun, 0) do
    Process.put(@after_commit_key, [fun | Process.get(@after_commit_key, [])])
    :ok
  end

  defp run_after_commit(pending) do
    committed = Process.get(@after_commit_key, [])

    if in_transaction?() do
      Process.put(@after_commit_key, committed ++ pending)
    else
      Process.delete(@after_commit_key)
      committed |> Enum.reverse() |> Enum.each(& &1.())
    end
  end

  defp commit_transaction(multi, opts) do
    # credo:disable-for-next-line Credo.Check.Warning.NoRepoTransaction
    case transaction(multi, opts) do
      {:ok, result} ->
        # Transaction succeeded, commit all collected Observatory updates
        Observatory.Public.commit_updates()
        {:ok, result}

      {:error, _operation, _failed_value, _changes_so_far} = error ->
        # Transaction failed, clear collected updates without committing
        Observatory.Public.clear_updates()
        error

      {:error, _} = error ->
        Observatory.Public.clear_updates()
        error
    end
  end
end
