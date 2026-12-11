defmodule Systems.Account.Profile do
  @moduledoc """
  A profile the SaaS offers its users, such as a panel's: its name, as `Systems.Account.User`'s
  `profiles` stores it (`Account.Public.add_profile/2`), and how the Admin page names it.
  Systems offer profiles with `c:Mica.System.profiles/0`; what a profile does is the SaaS's.
  """

  @doc "The name stored on the user."
  @callback name() :: String.t()

  @doc "How the Admin page names it."
  @callback label() :: String.t()
end
