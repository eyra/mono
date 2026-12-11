defmodule Mica.Registry.Type do
  @moduledoc """
  The rules `Mica.Tool.Type` and `Mica.ProjectItem.Type` share, for a registry
  (`Mica.Tools` or `Mica.ProjectItems`). A type is an atom in Elixir and its name
  in the database; the names are checked against the composition at runtime,
  like `Systems.Notify.ChannelName`. Not an `Ecto.Enum`: its values are fixed
  when the code compiles, and the types are only known at boot.

  - `cast/2` accepts an atom or a string that names a type of the composition and
    returns the atom. Any other name is an error: the reserved `none`, a retired
    type and an unknown name.
  - `dump/1` writes the name as a string.
  - `load/2` returns the atom for a type of the composition, found by its name, so
    a stored name never creates an atom. Any other name loads as the string
    itself: `"none"`, a retired type and an unknown name. The row still loads,
    with nothing behind it.
  """

  def cast(registry, name) when is_atom(name) or is_binary(name) do
    case known(registry, name) do
      nil -> :error
      type -> {:ok, type}
    end
  end

  def cast(_registry, _), do: :error

  def dump(name) when is_atom(name) and not is_nil(name), do: {:ok, Atom.to_string(name)}
  def dump(name) when is_binary(name), do: {:ok, name}
  def dump(_), do: :error

  def load(registry, name) when is_binary(name), do: {:ok, known(registry, name) || name}
  def load(_registry, _), do: :error

  defp known(registry, name) do
    name = to_string(name)
    registry.all() |> Enum.map(& &1.type()) |> Enum.find(&(Atom.to_string(&1) == name))
  end
end
