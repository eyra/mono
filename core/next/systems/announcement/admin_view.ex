defmodule Next.Systems.Announcement.AdminView do
  @moduledoc """
  The Announcements tab on the Admin page: the list of announcements. A row
  opens its announcement on its page (`Next.Systems.Announcement.ComposePage`).
  New announcement creates a draft and opens it; Copy on a row creates a
  draft with that announcement's kind, priority and text and opens it.

  Only system admins with the `announcements` flag on see the list
  (`@vm.allowed?`); every event checks both again.
  """
  use NextWeb, :embedded_live_view
  use Mica.FeatureFlags

  alias Frameworks.Pixel.Button
  alias Frameworks.Pixel.Text
  alias Next.Systems.Announcement
  alias Phoenix.LiveView.JS
  alias Systems.Admin
  alias Systems.Observatory

  def dependencies(), do: [:current_user, :locale]

  def get_model(:not_mounted_at_router, _session, _assigns) do
    Observatory.SingletonModel.instance()
  end

  @impl true
  def mount(:not_mounted_at_router, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def handle_event(event, params, %{assigns: %{current_user: user}} = socket) do
    if feature_enabled?(:announcements) and Admin.Public.admin?(user) do
      handle_allowed_event(event, params, socket)
    else
      {:noreply, socket}
    end
  end

  defp handle_allowed_event(
         "new_announcement",
         _params,
         %{assigns: %{current_user: user}} = socket
       ) do
    {:ok, announcement} = Announcement.Public.create_announcement(user)
    {:noreply, open(socket, announcement)}
  end

  # Ids are bigints: anything else is an unknown announcement.
  @max_id 9_223_372_036_854_775_807

  defp handle_allowed_event(
         "copy_announcement",
         %{"item" => id},
         %{assigns: %{current_user: user}} = socket
       ) do
    with {id, ""} when id in 1..@max_id <- Integer.parse(to_string(id)),
         %Announcement.Model{} = original <- Announcement.Public.get_announcement(id),
         {:ok, copy} <- Announcement.Public.copy_announcement(user, original) do
      {:noreply, open(socket, copy)}
    else
      _ -> {:noreply, socket}
    end
  end

  defp handle_allowed_event(_event, _params, socket), do: {:noreply, socket}

  defp open(socket, %Announcement.Model{id: id}) do
    push_navigate(socket, to: Announcement.Private.compose_path(id))
  end

  @impl true
  def render(%{vm: %{allowed?: false}} = assigns) do
    ~H"""
    <div data-testid="announcement-admin-view"></div>
    """
  end

  def render(assigns) do
    ~H"""
    <div data-testid="announcement-admin-view">
      <Area.page>
        <Margin.y id={:page_top} />
        <div class="flex flex-row items-center">
          <Text.title2 margin="">
            <%= @vm.title %> <span class="text-primary"><%= @vm.count %></span>
          </Text.title2>
          <div class="flex-grow" />
          <div class="h-full pt-2px lg:pt-1">
            <Button.dynamic {@vm.new_button} testid="new-announcement-button" />
          </div>
        </div>
        <.spacing value="M" />

        <%= if @vm.items == [] do %>
          <Text.body_large><%= @vm.empty_text %></Text.body_large>
        <% else %>
          <.announcement_list head_cells={@vm.head_cells} items={@vm.items} />
        <% end %>
      </Area.page>
    </div>
    """
  end

  attr(:head_cells, :list, required: true)
  attr(:items, :list, required: true)

  # A click on Copy is handled by Copy alone: LiveView sends the event of the
  # nearest `phx-click`, not the row's as well.
  defp announcement_list(assigns) do
    ~H"""
    <table class="w-full table-fixed text-left" data-testid="announcement-list">
      <thead>
        <tr class="h-8 text-tablehead font-tablehead text-grey2">
          <%= for cell <- @head_cells do %>
            <th><%= cell %></th>
          <% end %>
          <th class="w-24"></th>
        </tr>
      </thead>
      <tbody>
        <%= for item <- @items do %>
          <tr
            class="h-12 border-t border-grey4 font-body text-bodysmall cursor-pointer hover:bg-grey5"
            phx-click={JS.navigate(item.path)}
            data-testid={"announcement-row-#{item.id}"}
          >
            <td><%= item.kind %></td>
            <td class="truncate pr-4"><%= item.title %></td>
            <td><%= item.priority %></td>
            <td><%= item.published %></td>
            <td><%= item.recipient_count %></td>
            <td class="text-right">
              <Button.dynamic {item.copy_button} testid={"copy-announcement-#{item.id}"} />
            </td>
          </tr>
        <% end %>
      </tbody>
    </table>
    """
  end
end
