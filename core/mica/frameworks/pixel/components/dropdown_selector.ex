defmodule Frameworks.Pixel.DropdownSelector do
  use MicaWeb, :live_component
  use Frameworks.Pixel.FabricBridge

  import Frameworks.Pixel.FormHelpers, only: [get_border_color: 1]

  alias Frameworks.Pixel.Dropdown
  alias Frameworks.Pixel.Text

  # Warning update
  @impl true
  def update(
        %{model: %{warning: warning}},
        socket
      ) do
    {:ok, socket |> assign(warning: warning)}
  end

  # Realtime update
  @impl true
  def update(
        %{model: %{options: options}},
        socket
      ) do
    {
      :ok,
      socket
      |> assign(options: options)
      |> validate_selection()
      |> update_selector_text()
    }
  end

  # Initial update
  @impl true
  def update(
        %{
          id: id,
          options: options,
          selected_option_index: selected_option_index,
          background: background,
          debounce: debounce
        },
        socket
      ) do
    {
      :ok,
      socket
      |> assign(
        id: id,
        options: options,
        selected_option_index: selected_option_index,
        selected_option: nil,
        background: background,
        debounce: debounce,
        show_options?: false,
        warning: nil
      )
      |> validate_selection()
      |> update_selector_text()
    }
  end

  defp validate_selection(
         %{assigns: %{selected_option: nil, selected_option_index: nil}} = socket
       ) do
    socket
  end

  defp validate_selection(
         %{
           assigns: %{
             options: options,
             selected_option_index: selected_option_index,
             selected_option: nil
           }
         } = socket
       ) do
    case Enum.at(options, selected_option_index) do
      nil ->
        socket
        |> assign(
          selected_option_index: nil,
          selected_option: nil
        )

      selected_option ->
        socket
        |> assign(selected_option: selected_option)
    end
  end

  defp validate_selection(
         %{
           assigns: %{
             options: options,
             selected_option: %{id: selected_option_id},
             selected_option_index: nil
           }
         } = socket
       ) do
    selected_option_index = Enum.find_index(options, &(&1.id == selected_option_id))

    case selected_option_index do
      nil ->
        warning = dgettext("link-lab", "update.warning.time.slot.no.longer.available")

        socket
        |> emit_to_parent({"dropdown_reset", %{}})
        |> assign(selected_option_index: nil, selected_option: nil, warning: warning)

      index ->
        socket |> assign(selected_option_index: index, warning: nil)
    end
  end

  defp update_selector_text(%{assigns: %{selected_option_index: nil}} = socket) do
    socket |> assign(selector_text: "-")
  end

  defp update_selector_text(
         %{assigns: %{options: options, selected_option_index: selected_option_index}} = socket
       ) do
    selector_text =
      options
      |> Enum.at(selected_option_index)
      |> Map.get(:label)

    socket |> assign(selector_text: selector_text)
  end

  @impl true
  def handle_event(
        "toggle_options",
        _,
        %{assigns: %{show_options?: show_options?}} = socket
      ) do
    {
      :noreply,
      socket
      |> assign(
        show_options?: !show_options?,
        warning: nil
      )
      |> emit_to_parent({"dropdown_toggle", %{show_options?: !show_options?}})
    }
  end

  @impl true
  def handle_event(
        "option_click",
        %{"item" => selected_item},
        %{assigns: %{options: options}} = socket
      ) do
    case find_option(options, selected_item) do
      nil ->
        {:noreply, socket}

      {selected_option, selected_option_index} ->
        {
          :noreply,
          socket
          |> assign(
            selected_option: selected_option,
            selected_option_index: selected_option_index,
            show_options?: false
          )
          |> update_selector_text()
          |> emit_to_parent({"dropdown_selected", %{option: selected_option}})
        }
    end
  end

  defp find_option(options, selected_item) when is_binary(selected_item) do
    with {index, ""} when index >= 0 <- Integer.parse(selected_item),
         %{} = option <- Enum.at(options, index) do
      {option, index}
    else
      _ -> nil
    end
  end

  defp find_option(_options, _selected_item), do: nil

  defp icon(%{show_options?: false}), do: :dropdown
  defp icon(_), do: :dropup

  @impl true
  def render(assigns) do
    ~H"""
    <div phx-click="toggle_options" phx-target={@myself}>
      <div class={"text-grey1 text-bodymedium font-body pl-3 w-full border-2 border-solid rounded h-44px #{get_border_color({@show_options?, @warning != nil, @background})}"}>
        <div class="flex flex-row items-center h-full w-full cursor-pointer">
          <Text.body_medium><span class="whitespace-pre-wrap"><%= @selector_text %></span></Text.body_medium>
          <div class="flex-grow" />
          <img class="mr-3" src={~m"/images/icons/#{"#{icon(assigns)}.svg"}"} alt="Dropdown">
        </div>
      </div>
      <%!-- The list unfolds in the flow and pushes what's below down: an overlay
           would be clipped by a dialog's scroll area. --%>
      <%= if @show_options? do %>
        <div class="mt-1 w-full" data-testid={"#{@id}-options"}>
          <Dropdown.options options={@options} target={@myself} />
        </div>
      <% end %>
      <%= if @warning do %>
        <div>
          <.spacing value="XXS" />
          <div class="text-warning text-caption font-caption"><%= @warning %></div>
        </div>
      <% end %>
    </div>
    """
  end
end
