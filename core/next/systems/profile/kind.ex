defmodule Next.Systems.Profile.Kind do
  @moduledoc """
  A profile of Next: a `Systems.Account.Profile` (its name and label) that also adds a
  part to the app's Home (`Next.Systems.Profile.HomeBFFPage`). A user with several
  profiles gets the part of each. `Next.Systems.Profile.Public.kinds/0` lists them.
  """

  @type part :: %{link: struct() | nil, questionnaires: [struct()]}

  @doc """
  Its part of Home: a link under the hero (a `Systems.BFF.Blocks.Section`, or nil), and
  its questionnaires under "Contribute to research".
  """
  @callback home_part(Systems.Account.User.t()) :: part()
end
