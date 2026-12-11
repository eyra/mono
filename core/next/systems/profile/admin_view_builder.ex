defmodule Next.Systems.Profile.AdminViewBuilder do
  @moduledoc """
  View model of the Profiles tab (`Next.Systems.Profile.AdminView`): the account found by
  its email address (`found`: a user, `:not_found`, or nil before a search), with one item
  per profile in `Profile.Public.kinds/0`, on or off. Only system admins get it
  (`allowed?`).
  """
  use Gettext, backend: MicaWeb.Gettext

  alias Next.Systems.Profile
  alias Systems.Account
  alias Systems.Admin

  def view_model(_model, assigns) do
    %{
      allowed?: admin?(Map.get(assigns, :current_user)),
      title: dgettext("eyra-profile", "admin.title"),
      intro: dgettext("eyra-profile", "admin.intro"),
      email_label: dgettext("eyra-profile", "admin.email.label"),
      email: Map.get(assigns, :email, ""),
      find_button: find_button(),
      result: result(Map.get(assigns, :found))
    }
  end

  defp admin?(nil), do: false
  defp admin?(user), do: Admin.Public.admin?(user)

  defp find_button do
    %{
      action: %{type: :submit},
      face: %{type: :primary, label: dgettext("eyra-profile", "admin.find.button")}
    }
  end

  defp result(nil), do: nil
  defp result(:not_found), do: %{not_found: dgettext("eyra-profile", "admin.not_found")}

  defp result(%Account.User{email: email} = user) do
    %{
      user_label: "#{Account.User.label(user)} · #{email}",
      items:
        Enum.map(Profile.Public.kinds(), fn kind ->
          %{
            id: kind.name(),
            label: kind.label(),
            on?: Account.Public.has_profile?(user, kind.name())
          }
        end)
    }
  end
end
