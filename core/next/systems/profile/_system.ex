defmodule Next.Systems.Profile.System do
  @moduledoc """
  Profiles in the native app. A user can have several (`Systems.Account.User`'s
  `profiles`), and they decide the app's Home (`Profile.HomeBFFPage`, in place of
  Mica's Home): each profile, a `Profile.Kind`, adds its part.

  A user gets a profile by signing in through Centerdata (`liss`, `Next.Systems.Liss`),
  by the domain of their email address (`eyra` for @eyra.co, `Profile.Public`), or from a
  system admin in a user's dialog on Admin → Users. It offers `eyra`; `Liss.System`
  offers `liss`.
  """
  use Mica.System

  alias Next.Systems.Profile

  def signal_handlers, do: [Profile.Switch]

  def override_bff_pages, do: %{home: Profile.HomeBFFPage}

  def profiles, do: [Profile.EyraProfile]

  # Gives the domain profiles to the accounts that existed before them.
  def seeds(_deploy_env), do: Profile.Public.give_domain_profiles()
end
