defmodule Systems.Storage.EndpointParticipantsView do
  use MicaWeb, :live_component_fabric

  alias Frameworks.Pixel.Spinner
  alias MicaWeb.UI.Timestamp
  alias Systems.Storage

  # Lists the endpoint after the page has connected (`start_loading`), as
  # `EndpointFilesView` does: not on the static render or on every update, but again
  # when the endpoint changes (`EndpointContentPage.handle_view_model_updated/1`).
  @impl true
  def update(%{endpoint: endpoint, timezone: timezone}, socket) do
    socket = assign(socket, endpoint: endpoint, timezone: timezone)

    if Map.has_key?(socket.assigns, :participants) do
      {:ok, socket}
    else
      {:ok, socket |> assign(participants: nil) |> send_event(:self, "start_loading")}
    end
  end

  @impl true
  def handle_event(
        "start_loading",
        _payload,
        %{assigns: %{endpoint: endpoint, timezone: timezone}} = socket
      ) do
    participants =
      endpoint
      |> Storage.Public.list_files()
      |> Storage.Donations.summaries()
      |> Enum.map(&stamp_last_donation(&1, timezone))

    {:noreply, socket |> assign(participants: participants)}
  end

  defp stamp_last_donation(%{last_donation: nil} = summary, _timezone), do: summary

  defp stamp_last_donation(%{last_donation: last_donation} = summary, timezone) do
    %{summary | last_donation: last_donation |> Timestamp.convert(timezone) |> Timestamp.stamp()}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div data-testid="participants-view">
      <Area.page>
        <Margin.y id={:page_top} />
        <div class="flex flex-row items-center gap-3">
          <Text.title2 margin=""><%= dgettext("eyra-storage", "tabbar.item.participants") %></Text.title2>
          <%= if @participants do %>
            <Text.title2 margin=""><span class="text-primary"><%= Enum.count(@participants) %></span></Text.title2>
          <% else %>
            <Spinner.static size="w-8 h-8" color="primary" />
          <% end %>
        </div>
        <%= if @participants do %>
          <.spacing value="M" />
          <%= if Enum.empty?(@participants) do %>
            <Text.body_large><%= dgettext("eyra-storage", "participants.empty.description") %></Text.body_large>
          <% else %>
            <Text.body_large><%= dgettext("eyra-storage", "participants.description") %></Text.body_large>
            <.spacing value="M" />
            <Storage.Html.participants_table participants={@participants} />
          <% end %>
        <% end %>
      </Area.page>
    </div>
    """
  end
end
