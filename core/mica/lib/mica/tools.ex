defmodule Mica.Tools do
  @moduledoc "The tool types of the composition (`c:Mica.System.tools/0`)."

  import Ecto.Query, only: [from: 2]

  alias Systems.Workflow.ToolRefModel

  @doc "The `Mica.Tool` modules, in `c:Mica.SaaS.systems/0` order."
  def all, do: Mica.SaaS.tools()

  @doc """
  The tool types the composition retired (`c:Mica.System.retired_tools/0`): no
  tool uses them, and references to them load without a tool.
  """
  def retired, do: Mica.SaaS.retired_tools()

  @doc "The `Mica.Tool` module of a type, or `nil`."
  def get(type) when is_atom(type), do: Enum.find(all(), &(&1.type() == type))

  @doc "The `Mica.Tool` module of a type. Raises for a type the composition doesn't have."
  def fetch!(type) when is_atom(type) do
    get(type) || raise ArgumentError, "no tool type #{inspect(type)} in the composition"
  end

  @doc "The type of a tool struct or schema, or `nil` for a schema that is no tool."
  @spec type_of(struct() | module()) :: atom() | nil
  def type_of(%module{}), do: type_of(module)

  def type_of(schema) when is_atom(schema) do
    case Enum.find(all(), &(&1.schema() == schema)) do
      nil -> nil
      tool -> tool.type()
    end
  end

  @doc """
  Loads the `tool` of every `Systems.Workflow.ToolRefModel` in `data` whose tool
  isn't loaded yet: a ref, a list, or refs nested in loaded associations (an
  assignment's workflow items, for example). One query per type. `:down` loads
  each tool with its own graph (`preload_graph(:down)`), `:record` the tool row
  only. A ref of `none`, of a retired or unknown type, or whose tool row is
  missing gets `nil`.

  `Mica.Repo.preload/3` runs it for the `tool:` entry of a preload graph
  (`ToolRefModel.preload_graph/1`).
  """
  def preload(data, depth \\ :down) when depth in [:down, :record] do
    tools = data |> collect([]) |> load(depth)
    fill(data, tools)
  end

  @doc """
  Takes the `tool:` entries out of a preload graph for `schema`, following its
  associations, and returns the graph Ecto can run and the depth they asked for:
  `:down`, `:record`, or `nil` when the graph names no tool.
  """
  def split_preloads(schema, preloads) do
    {preloads, depths} = split(schema, preloads, [])

    depth =
      cond do
        :down in depths -> :down
        :record in depths -> :record
        true -> nil
      end

    {preloads, depth}
  end

  defp split(ToolRefModel, :tool, depths), do: {[], [:down | depths]}
  defp split(ToolRefModel, {:tool, depth}, depths), do: {[], [depth | depths]}

  defp split(schema, preloads, depths) when is_list(preloads) do
    {preloads, depths} =
      Enum.reduce(preloads, {[], depths}, fn preload, {kept, depths} ->
        {preload, depths} = split(schema, preload, depths)
        {[preload | kept], depths}
      end)

    {preloads |> Enum.reverse() |> List.flatten(), depths}
  end

  defp split(schema, {key, nested}, depths) when is_atom(key) do
    case related(schema, key) do
      nil -> {{key, nested}, depths}
      related -> split_nested(related, key, nested, depths)
    end
  end

  defp split(_schema, preload, depths), do: {preload, depths}

  defp split_nested(related, key, {%Ecto.Query{} = query, nested}, depths) do
    {nested, depths} = split(related, nested, depths)
    {{key, {query, nested}}, depths}
  end

  defp split_nested(related, key, nested, depths) when is_atom(nested) or is_list(nested) do
    {nested, depths} = split(related, nested, depths)
    {{key, nested}, depths}
  end

  defp split_nested(_related, key, nested, depths), do: {{key, nested}, depths}

  defp related(schema, key) do
    with true <- is_atom(schema) and function_exported?(schema, :__schema__, 1),
         %{related: related} <- schema.__schema__(:association, key) do
      related
    else
      _ -> nil
    end
  end

  # The refs to load, wherever they sit in loaded data.
  defp collect(%ToolRefModel{tool: :not_loaded} = ref, acc), do: collect_assocs(ref, [ref | acc])

  defp collect(%{__meta__: %Ecto.Schema.Metadata{}} = struct, acc),
    do: collect_assocs(struct, acc)

  defp collect(list, acc) when is_list(list), do: Enum.reduce(list, acc, &collect/2)
  defp collect(_other, acc), do: acc

  defp collect_assocs(%schema{} = struct, acc) do
    Enum.reduce(schema.__schema__(:associations), acc, &collect(Map.get(struct, &1), &2))
  end

  defp load(refs, depth) do
    refs
    |> Enum.filter(&(is_atom(&1.tool_type) and not is_nil(&1.tool_type) and &1.tool_id))
    |> Enum.group_by(& &1.tool_type, & &1.tool_id)
    |> Enum.flat_map(fn {type, ids} -> load_type(type, Enum.uniq(ids), depth) end)
    |> Map.new()
  end

  defp load_type(type, ids, depth) do
    case get(type) do
      nil ->
        []

      tool ->
        schema = tool.schema()
        graph = if depth == :down, do: schema.preload_graph(:down), else: []

        from(t in schema, where: t.id in ^ids)
        |> Mica.Repo.all()
        |> Mica.Repo.preload(graph)
        |> Enum.map(&{{type, &1.id}, &1})
    end
  end

  defp fill(%ToolRefModel{tool: :not_loaded} = ref, tools) do
    ref
    |> Map.put(:tool, Map.get(tools, {ref.tool_type, ref.tool_id}))
    |> fill_assocs(tools)
  end

  defp fill(%{__meta__: %Ecto.Schema.Metadata{}} = struct, tools), do: fill_assocs(struct, tools)
  defp fill(list, tools) when is_list(list), do: Enum.map(list, &fill(&1, tools))
  defp fill(other, _tools), do: other

  defp fill_assocs(%schema{} = struct, tools) do
    Enum.reduce(schema.__schema__(:associations), struct, fn assoc, struct ->
      Map.update!(struct, assoc, &fill(&1, tools))
    end)
  end
end
