defmodule Mica.Tool.Type do
  @moduledoc """
  The type of a tool reference (`tool_refs.tool_type`): a `Mica.Tool` type as an
  atom, stored as its name and checked against `Mica.Tools` at runtime. `"none"`,
  a retired type (`Mica.Tools.retired/0`) and an unknown name load as strings,
  so their references load without a tool. The rules: `Mica.Registry.Type`.
  """
  use Ecto.Type

  @impl true
  def type, do: :string

  @impl true
  def cast(name), do: Mica.Registry.Type.cast(Mica.Tools, name)

  @impl true
  def dump(name), do: Mica.Registry.Type.dump(name)

  @impl true
  def load(name), do: Mica.Registry.Type.load(Mica.Tools, name)
end
