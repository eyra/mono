defmodule Systems.License.Switch do
  @moduledoc """
  Tells that a condition of `License.Public.check/4` changed for a user: a
  license (`{:license, :updated}`), their membership of an organisation
  (`{:org_member, _}`) or their place on a pool's researcher list
  (`{:pool, :researchers_updated}`). Dispatches `{:license, :check_changed}`
  with the user once the change has committed; the Switches of the pages
  where the check runs then update that user's open pages, which run the
  check again (UC-LINK-03 A2).
  """
  use Frameworks.Signal.Handler

  alias Mica.Repo

  @impl true
  def intercept({:license, :updated}, %{user: user}), do: check_changed(user)

  @impl true
  def intercept({:org_member, _}, %{user: user}), do: check_changed(user)

  @impl true
  def intercept({:pool, :researchers_updated}, %{user: user}), do: check_changed(user)

  # Licenses are saved with the signal inside the transaction; the pages must
  # read the committed change.
  defp check_changed(user) do
    if Repo.in_transaction?() do
      Repo.after_commit(fn -> dispatch!({:license, :check_changed}, %{user: user}) end)
    else
      dispatch!({:license, :check_changed}, %{user: user})
    end

    :ok
  end
end
