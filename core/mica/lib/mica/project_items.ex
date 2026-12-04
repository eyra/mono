defmodule Mica.ProjectItems do
  @moduledoc "The project item types of the composition (`c:Mica.System.project_items/0`)."

  @doc "The `Mica.ProjectItem` modules, in `c:Mica.SaaS.systems/0` order."
  def all, do: Mica.SaaS.project_items()

  @doc """
  The project item types the composition retired
  (`c:Mica.System.retired_project_items/0`): no item type uses them, and items of
  these types load without a target.
  """
  def retired, do: Mica.SaaS.retired_project_items()

  @doc "The `Mica.ProjectItem` module of a type, or `nil`."
  def get(type) when is_atom(type), do: Enum.find(all(), &(&1.type() == type))

  @doc "The `Mica.ProjectItem` module of a type. Raises for a type the composition doesn't have."
  def fetch!(type) when is_atom(type) do
    get(type) || raise ArgumentError, "no project item type #{inspect(type)} in the composition"
  end

  @doc "The type of a target struct or schema, or `nil` for a schema that is no item type."
  @spec type_of(struct() | module()) :: atom() | nil
  def type_of(%module{}), do: type_of(module)

  def type_of(schema) when is_atom(schema) do
    case Enum.find(all(), &(&1.schema() == schema)) do
      nil -> nil
      item -> item.type()
    end
  end
end
