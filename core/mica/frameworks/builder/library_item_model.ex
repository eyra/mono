defmodule Frameworks.Builder.LibraryItemModel do
  @moduledoc """
  An item a builder can add. `required?` is copied onto what is added: only required
  items count when deciding whether a participant finished their tasks.

  `special` is the kind stored on what is added; it is `id` unless several items of one
  kind are offered, such as a questionnaire block per Alliance. `tool_attrs` are given to
  the tool the item creates, such as the Alliance a questionnaire launches at.
  """

  @type t :: %__MODULE__{
          id: atom() | binary(),
          special: atom() | nil,
          type: atom() | tuple(),
          title: binary(),
          description: binary() | nil,
          tags: list(binary()) | nil,
          required?: boolean(),
          tool_attrs: map()
        }

  defstruct [:id, :special, :type, :title, :description, :tags, required?: true, tool_attrs: %{}]

  @doc "The kind stored on what `item` adds."
  def special(%__MODULE__{special: nil, id: id}), do: id
  def special(%__MODULE__{special: special}), do: special
end
