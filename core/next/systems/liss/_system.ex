defmodule Next.Systems.Liss.System do
  @moduledoc """
  The LISS panel in the native app. A user who signs in through Centerdata gets the
  `liss` profile (`Liss.Profile`), which puts the LISS panel on the app's Home
  (`Next.Systems.Profile`); the `panel` page lists the LISS questionnaires, available
  and finished, and the `helpdesk` page says how to reach the LISS helpdesk.
  """
  use Mica.System

  import Ecto.Query

  alias Mica.Repo
  alias Next.Systems.Liss
  alias Systems.Account

  def signal_handlers, do: [Liss.Switch]

  def bff_pages, do: %{panel: Liss.PanelBFFPage, helpdesk: Liss.HelpdeskBFFPage}

  def profiles, do: [Liss.Profile]

  # Gives `liss` to the users who signed in through Centerdata before the profile existed.
  def seeds(_deploy_env) do
    profile = Liss.Public.profile()

    from(u in Account.User,
      where:
        u.id in subquery(from(c in Account.Auth.Centerdata.UserModel, select: c.user_id)) and
          fragment("NOT (? = ANY(?))", ^profile, u.profiles)
    )
    |> Repo.update_all(push: [profiles: profile])

    :ok
  end
end
