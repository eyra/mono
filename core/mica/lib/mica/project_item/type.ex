defmodule Mica.ProjectItem.Type do
  @moduledoc """
  The type of a project item (`project_items.item_type`): a `Mica.ProjectItem`
  type as an atom, stored as its name and checked against `Mica.ProjectItems` at
  runtime. `"none"`, a retired type (`Mica.ProjectItems.retired/0`) and an unknown
  name load as strings, so their items load without a target. The rules:
  `Mica.Registry.Type`.
  """
  use Ecto.Type

  @impl true
  def type, do: :string

  @impl true
  def cast(name), do: Mica.Registry.Type.cast(Mica.ProjectItems, name)

  @impl true
  def dump(name), do: Mica.Registry.Type.dump(name)

  @impl true
  def load(name), do: Mica.Registry.Type.load(Mica.ProjectItems, name)
end
