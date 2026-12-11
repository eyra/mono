defmodule Systems.Admin.AccountView do
  use MicaWeb, :embedded_live_view

  alias Frameworks.Pixel.SearchBar
  alias Frameworks.Pixel.Selector
  alias Frameworks.Pixel.Text
  alias Frameworks.Pixel.UserListItem

  alias Systems.Admin
  alias Systems.Observatory

  def dependencies(), do: [:current_user]

  def get_model(:not_mounted_at_router, _session, _assigns) do
    Observatory.SingletonModel.instance()
  end

  @impl true
  def mount(:not_mounted_at_router, _session, socket) do
    {
      :ok,
      socket
      |> assign(query_string: "")
    }
  end

  # Events

  @impl true
  def handle_event("manage_user", %{"item" => user_id_string}, socket) do
    if Admin.Public.admin?(socket.assigns.current_user) do
      modal = Admin.AccountViewBuilder.build_user_modal(String.to_integer(user_id_string))
      {:noreply, socket |> present_modal(modal)}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def consume_event(
        %{name: :search_query, payload: %{query: query, query_string: query_string}},
        socket
      ) do
    {
      :stop,
      socket
      |> assign(query: query, query_string: query_string)
      |> update_view_model()
    }
  end

  @impl true
  def consume_event(
        %{name: :active_item_ids, payload: %{active_item_ids: active_filters}},
        socket
      ) do
    {
      :stop,
      socket
      |> assign(active_filters: active_filters)
      |> update_view_model()
    }
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div data-testid="account-view">
      <Area.page>
        <Margin.y id={:page_top} />
        <Text.title2 testid="account-title">
          <%= @vm.title %> <span class="text-primary"><%= @vm.user_count %></span>
        </Text.title2>
        <div class="flex flex-row gap-3 items-center">
          <div class="font-label text-label">Filter:</div>
            <.live_component
              module={Selector}
              id={:account_filters}
              items={@vm.filter_labels}
              type={:label}
            />
          <div class="flex-grow" />
          <div class="flex-shrink-0">
            <.live_component
              module={SearchBar}
              id={:account_search_bar}
              query_string={@query_string}
              placeholder={@vm.search_placeholder}
              debounce="200"
            />
          </div>
        </div>
        <.spacing value="M" />

        <table class="w-full" data-testid="user-list">
          <%= for user_item <- @vm.users do %>
            <UserListItem.row item={user_item} />
          <% end %>
        </table>
      </Area.page>
    </div>
    """
  end
end
