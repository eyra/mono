defmodule Systems.Admin.AccountViewBuilder do
  @moduledoc """
  ViewBuilder for the Admin AccountView.

  Builds the view model for user account management including:
  - User list with filtering and search
  - Per user a menu button that opens the user dialog (`Systems.Admin.UserModalView`)

  The user list is capped at @max_users; user_count reflects the
  unfiltered match count so admins can tell when results were trimmed.

  The matching itself is `Systems.Admin.Public.list_matching_users/2`.
  """
  use Gettext, backend: MicaWeb.Gettext

  alias Mica.ImageHelpers
  alias Systems.Account
  alias Systems.Admin
  alias Systems.License
  alias Systems.Pool

  @max_users 50

  def view_model(_model, assigns) do
    active_filters = Map.get(assigns, :active_filters, [:creator])
    query = Map.get(assigns, :query, [])

    filtered = filter_user_list(active_filters, query)

    users =
      filtered
      |> Enum.take(@max_users)
      |> Enum.map(&build_user_item/1)

    %{
      title: dgettext("eyra-admin", "account.title"),
      filter_labels: Admin.UserFilters.labels(active_filters, filters()),
      active_filters: active_filters,
      search_placeholder: dgettext("eyra-admin", "search.placeholder"),
      users: users,
      user_count: length(filtered)
    }
  end

  # A filter per license in use, so Pay-in only behind its flag.
  defp filters do
    Admin.UserFilters.values() -- (License.Model.licenses() -- License.Public.licenses())
  end

  @doc """
  Builds the (uncapped) list of user items with filters and search query
  applied. Kept public to support direct testing of filter behaviour.
  """
  def build_user_items(active_filters, query) do
    active_filters
    |> filter_user_list(query)
    |> Enum.map(&build_user_item/1)
  end

  defp filter_user_list(active_filters, query) do
    Admin.Public.list_matching_users(active_filters, query)
  end

  @doc """
  Builds the view-model item for a single user. Public for direct testing.
  """
  def build_user_item(%Account.User{} = user) do
    %{
      photo_url: ImageHelpers.get_photo_url(user.profile),
      name: user.displayname,
      email: user.email,
      info: build_user_info(user),
      action_buttons: [build_menu_button(user)]
    }
  end

  @doc "The dialog of the user with `user_id`: account, profiles and licenses."
  def build_user_modal(user_id) do
    LiveNest.Modal.prepare_live_view(
      Admin.UserModalView.modal_id(),
      Admin.UserModalView,
      session: [user_id: user_id],
      style: :sheet
    )
  end

  defp build_user_info(%Account.User{} = user) do
    case Pool.Public.list_by_participant(user) do
      [] -> ""
      pools -> "Pools: " <> Enum.map_join(pools, ", ", & &1.name)
    end
  end

  defp build_menu_button(%Account.User{id: id}) do
    %{
      action: %{type: :send, event: "manage_user", item: id, target: "#admin_account_view"},
      face: %{type: :icon, icon: :more_horizontal, alt: dgettext("eyra-admin", "user.menu.alt")}
    }
  end
end
