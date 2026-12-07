defmodule Systems.Desktop.View do
  use MicaWeb, :live_component_fabric

  alias Frameworks.Pixel.Grid
  alias Frameworks.Pixel.Text
  alias Systems.NextAction
  alias Systems.Project

  @impl true
  def update(%{vm: vm}, socket) do
    {:ok, socket |> assign(vm: vm)}
  end

  @impl true
  def handle_event(
        "card_clicked",
        %{"item" => card_id},
        %{assigns: %{vm: %{content_items: content_items}}} = socket
      ) do
    card_id = String.to_integer(card_id)
    %{path: path} = Enum.find(content_items, &(&1.id == card_id))
    {:noreply, push_navigate(socket, to: path)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <Area.content>
        <Margin.y id={:page_top} />
        <%= if @vm.next_best_action do %>
          <div>
            <NextAction.View.highlight {@vm.next_best_action} />
            <.spacing value="XL" />
          </div>
        <% end %>
        <%= for section <- @vm.sections_before_recent_items do %>
          <div id={"desktop_section_#{section.id}"}>
            <.section section={section} />
            <.spacing value="XL" />
          </div>
        <% end %>
        <.title
          title={dgettext("eyra-dashboard", "recent-items.title")}
          count={Enum.count(@vm.content_items)}
        />
        <Margin.y id={:title2_bottom} />
        <Grid.dynamic>
          <%= for card <- @vm.content_items do %>
            <Project.CardView.dynamic card={card} />
          <% end %>
        </Grid.dynamic>
        <%= for section <- @vm.sections_after_recent_items do %>
          <div id={"desktop_section_#{section.id}"}>
            <.spacing value="XL" />
            <.section section={section} />
          </div>
        <% end %>
      </Area.content>
    </div>
    """
  end

  @doc "A Desktop title with the optional number behind it, as on Recent items and section headers."
  attr(:title, :string, required: true)
  attr(:count, :integer, default: nil)
  attr(:testid, :string, default: nil)

  def title(assigns) do
    ~H"""
    <Text.title2 testid={@testid}>
      <%= @title %>
      <span :if={@count} class="text-primary"> <%= @count %></span>
    </Text.title2>
    """
  end

  attr(:section, :map, required: true)

  defp section(assigns) do
    ~H"""
    <div class="flex items-center justify-between gap-4" data-testid="section-header">
      <div class="min-w-0"><.title title={@section.title} count={@section.count} /></div>
      <.link
        :if={@section.full_list}
        navigate={@section.full_list.to}
        aria-label={"#{@section.full_list.label} — #{@section.title}"}
        class="shrink-0 rounded"
        data-testid="section-full-list"
      >
        <Button.Face.plain_icon label={@section.full_list.label} icon={:forward} />
      </.link>
    </div>
    <Margin.y id={:title2_bottom} />
    <%= @section.module.render(%{vm: @section.vm}) %>
    """
  end
end
