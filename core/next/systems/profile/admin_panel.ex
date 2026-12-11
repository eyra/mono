defmodule Next.Systems.Profile.AdminPanel do
  @moduledoc "The Profiles tab on the Admin page, for system admins only."
  use Systems.Admin.Panel
  use Gettext, backend: MicaWeb.Gettext

  @impl true
  def id, do: :profiles

  @impl true
  def title, do: dgettext("eyra-profile", "admin.title")

  @impl true
  def audience, do: :admin

  @impl true
  def live_view, do: Next.Systems.Profile.AdminView
end
