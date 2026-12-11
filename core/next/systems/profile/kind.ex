defmodule Next.Systems.Profile.Kind do
  @moduledoc """
  A profile a user can have: its name, as `Systems.Account.User`'s `profiles` stores it,
  and the part it adds to the app's Home (`Next.Systems.Profile.HomeBFFPage`). A user with
  several profiles gets the part of each. `Next.Systems.Profile.Public.kinds/0` lists them.
  """

  @type part :: %{link: struct() | nil, questionnaires: [struct()]}

  @doc "The name stored on the user."
  @callback name() :: String.t()

  @doc "How the Admin page names it."
  @callback label() :: String.t()

  @doc """
  Its part of Home: a link under the hero (a `Systems.BFF.Blocks.Section`, or nil), and
  its questionnaires under "Contribute to research".
  """
  @callback home_part(Systems.Account.User.t()) :: part()
end
