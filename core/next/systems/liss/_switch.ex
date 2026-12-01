defmodule Next.Systems.Liss.Switch do
  @moduledoc "Gives the `liss` profile at every sign-in through Centerdata."
  use Frameworks.Concept.Switch

  alias Next.Systems.Liss
  alias Systems.Account

  @impl true
  def intercept({:user, :provider_signed_in}, %{user: user, provider: Account.Auth.Centerdata}) do
    Account.Public.add_profile(user, Liss.Public.profile())
  end

  @impl true
  def intercept({:user, :provider_signed_in}, _message), do: :ok
end
