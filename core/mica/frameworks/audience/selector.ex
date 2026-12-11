defmodule Frameworks.Audience.Selector do
  @moduledoc """
  One kind of condition an Audience can hold, `{name, arg}`: the
  system that knows what it means implements it and offers it with
  `c:Mica.System.audience_selectors/0`. `Frameworks.Audience.allows?/2` finds it by
  `name/0`; the SaaS refuses two selectors with the same name.
  """

  @doc "The name a condition gives, the first element of `{name, arg}`."
  @callback name() :: atom()

  @doc """
  Whether `user` meets the condition with `arg`. An `arg` that names nothing, or that
  the selector doesn't take, lets no one in.
  """
  @callback holds?(arg :: term(), user :: struct()) :: boolean()
end
