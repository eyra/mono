defmodule Systems.Account.IdentityProviderSelector do
  @moduledoc """
  The Audience condition `{:identity_provider, method}`: the user's account has the
  satellite of the sign-in method `method` (`Systems.Account.Auth.Methods`): it signed in
  with it, or a panel import enrolled it there. A method that isn't configured with a
  satellite lets no one in.
  """
  @behaviour Frameworks.Audience.Selector

  import Ecto.Query, only: [from: 2]

  alias Mica.Repo
  alias Systems.Account

  @impl true
  def name, do: :identity_provider

  @impl true
  def holds?(method, %Account.User{id: user_id}) when is_atom(method) do
    case Map.fetch(Account.Auth.Methods.satellites(), method) do
      {:ok, satellite} when not is_nil(satellite) ->
        Repo.exists?(from(s in satellite, where: s.user_id == ^user_id))

      _ ->
        false
    end
  end

  def holds?(_arg, _user), do: false
end
