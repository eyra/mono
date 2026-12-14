defmodule Systems.Account.ProfileViewBuilder do
  @moduledoc """
  Builder for ProfileView that constructs the view model for user profile editing.
  """
  use MicaWeb, :verified_routes
  use Gettext, backend: MicaWeb.Gettext

  alias Systems.Account

  def view_model(%Account.UserProfileEditModel{user_id: user_id} = entity, assigns) do
    user = Map.get(assigns, :user) || Account.Public.get_user!(user_id)
    changeset = Account.UserProfileEditModel.changeset(entity, :mount, %{})
    show_signout_button = Map.get(assigns, :show_signout_button, true)
    show_email = Map.get(assigns, :show_email, true)
    show_top_margin = Map.get(assigns, :show_top_margin, false)

    signout_button =
      if show_signout_button do
        %{
          action: %{type: :send, event: "signout"},
          face: %{
            type: :secondary,
            label: dgettext("eyra-ui", "menu.item.signout"),
            border_color: "border-delete",
            text_color: "text-delete",
            loading: Map.get(assigns, :signout_loading, false)
          }
        }
      else
        nil
      end

    %{
      title: dgettext("eyra-account", "profile.tab.profile.title"),
      changeset: changeset,
      entity: entity,
      user: user,
      signout_button: signout_button,
      delete_account: if(show_signout_button, do: delete_account(assigns)),
      show_email: show_email,
      show_top_margin: show_top_margin,
      photo_url: entity.photo_url,
      fullname_label: dgettext("eyra-account", "fullname.label"),
      displayname_label: dgettext("eyra-account", "displayname.label"),
      title_label: dgettext("eyra-account", "professionaltitle.label"),
      email_label: dgettext("eyra-account", "email.label"),
      choose_photo_text: dgettext("eyra-account", "choose.profile.photo.file"),
      choose_other_photo_text: dgettext("eyra-account", "choose.other.profile.photo.file")
    }
  end

  # Account deletion (`Account.Deletion`) sits next to Sign out: a button, then a
  # confirmation, or, for a user who still owns something, why it can't be done yet.
  defp delete_account(%{delete_step: :confirm}) do
    %{
      text: dgettext("eyra-account", "delete.warning"),
      buttons: [
        %{
          action: %{type: :send, event: "confirm_delete_account"},
          face: %{
            type: :primary,
            tone: :danger,
            label: dgettext("eyra-account", "delete.confirm.button")
          }
        },
        cancel_delete_button()
      ]
    }
  end

  defp delete_account(%{delete_step: :owner}) do
    %{text: dgettext("eyra-account", "delete.owner"), buttons: [cancel_delete_button()]}
  end

  defp delete_account(_assigns) do
    %{
      text: nil,
      buttons: [
        %{
          action: %{type: :send, event: "delete_account"},
          face: %{
            type: :plain,
            label: dgettext("eyra-account", "delete.button"),
            text_color: "text-delete"
          }
        }
      ]
    }
  end

  defp cancel_delete_button do
    %{
      action: %{type: :send, event: "cancel_delete_account"},
      face: %{type: :plain, label: dgettext("eyra-ui", "cancel.button")}
    }
  end
end
