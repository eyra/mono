defmodule Next.Systems.Profile.Switch do
  @moduledoc "Gives a new account the profile of its email address's domain (`Profile.Public`)."
  use Frameworks.Concept.Switch

  alias Next.Systems.Profile

  @impl true
  def intercept({:user, :created}, %{user: user}), do: Profile.Public.give_domain_profile(user)
end
