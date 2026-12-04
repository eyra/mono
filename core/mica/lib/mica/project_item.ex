defmodule Mica.ProjectItem do
  @moduledoc """
  A project item type: what a project item can hold. One module per type, listed
  by its system's `c:Mica.System.project_items/0`:

      defmodule Systems.Assignment.ProjectItem do
        use Mica.ProjectItem

        def type, do: :assignment
        def schema, do: Systems.Assignment.Model
      end

  The type is an atom; every project item stores its name as a string
  (`project_items.item_type`, through `Mica.ProjectItem.Type`), so it never
  changes. It is unique in the composition and never reused: `:none` is
  reserved, as it marks an item that holds nothing, and so is every name the
  composition retires (`c:Mica.System.retired_project_items/0`).

  Behaviour of a loaded target (tag, status, info) stays in the
  `Frameworks.Concept.Leaf` protocol.
  """

  @doc "The type, for example `:assignment`; stored as its name, `\"assignment\"`."
  @callback type() :: atom()

  @doc "The target's Ecto schema."
  @callback schema() :: module()

  @reserved [:none]

  @doc "Types no item type may use: `:none` marks an item that holds nothing."
  def reserved, do: @reserved

  defmacro __using__(_opts) do
    quote do
      @behaviour Mica.ProjectItem
    end
  end
end
