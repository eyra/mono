defmodule Frameworks.Pixel.Toolbar do
  @moduledoc """
  Toolbar LiveComponent that centralizes button event handling and forwards events
  to the parent via LiveNest events.
  """
  use MicaWeb, :live_component_fabric

  import Frameworks.Pixel.Line
  alias Frameworks.Pixel.Button

  @impl true
  def update(%{id: id, buttons: buttons} = assigns, socket) do
    close_button = Map.get(assigns, :close_button)
    mobile_close_button = Map.get(assigns, :mobile_close_button)
    # A host that pads its content itself, such as a modal, passes `padded: false`
    padded = Map.get(assigns, :padded, true)

    {
      :ok,
      socket
      |> assign(
        id: id,
        buttons: buttons,
        close_button: close_button,
        mobile_close_button: mobile_close_button,
        padded: padded
      )
      |> update_toolbar_buttons()
    }
  end

  defp update_toolbar_buttons(%{assigns: %{buttons: buttons, myself: myself}} = socket) do
    toolbar_buttons =
      buttons
      |> Enum.with_index()
      |> Enum.map(fn {button, index} ->
        rewrite_button_action(button, index, myself)
      end)

    assign(socket, toolbar_buttons: toolbar_buttons)
  end

  defp rewrite_button_action(%{action: %{event: event}, face: face} = button, _index, myself) do
    %{
      action: %{
        type: :send,
        event: "button_click",
        item: event,
        target: myself
      },
      face: face,
      testid: Map.get(button, :testid)
    }
  end

  @impl true
  def handle_event("button_click", %{"item" => client_event}, socket) do
    case find_action(socket, client_event) do
      {:ok, action} ->
        {:noreply, publish_event(socket, {:toolbar_action, %{action: action}})}

      :error ->
        {:noreply, socket}
    end
  end

  @impl true
  def handle_event("close_modal", %{"item" => element_id}, socket) do
    socket = publish_event(socket, {:close, %{modal_id: element_id}})
    {:noreply, socket}
  end

  # The client value is untrusted: match it against the events of the rendered
  # buttons instead of converting it, and ignore anything unknown.
  defp find_action(%{assigns: %{buttons: buttons}}, client_event) when is_binary(client_event) do
    case Enum.find(buttons, &("#{&1.action.event}" == client_event)) do
      nil -> :error
      %{action: %{event: event}} -> {:ok, to_action(event)}
    end
  end

  defp find_action(_socket, _client_event), do: :error

  # Only converts the server's own button events, so the atoms are bounded by the code.
  defp to_action(event) when is_atom(event), do: event
  defp to_action(event) when is_binary(event), do: String.to_atom(event)

  @impl true
  def render(assigns) do
    ~H"""
    <div data-testid="toolbar" class="w-full h-full bg-white">
      <div class={if @padded, do: "px-4 sm:px-8"}>
        <.line />
        <div class="flex flex-row w-full h-[56px] gap-4 sm:gap-8">
          <.close_button
            close_button={@close_button}
            mobile_close_button={@mobile_close_button}
            buttons={@toolbar_buttons}
          />
          <div class="flex-grow" />
          <%= for button <- @toolbar_buttons do %>
            <Button.dynamic {button} />
          <% end %>
        </div>
      </div>
    </div>
    """
  end

  attr(:close_button, :map, required: true)
  attr(:mobile_close_button, :map, default: nil)
  attr(:buttons, :list, default: [])

  defp close_button(%{close_button: nil} = assigns) do
    ~H""
  end

  defp close_button(%{mobile_close_button: nil} = assigns) do
    ~H"""
    <Button.dynamic {@close_button} />
    """
  end

  defp close_button(%{buttons: []} = assigns) do
    ~H"""
    <Button.dynamic {@close_button} />
    """
  end

  defp close_button(assigns) do
    ~H"""
    <div class="sm:hidden">
      <Button.dynamic {@mobile_close_button} />
    </div>
    <div class="hidden sm:block">
      <Button.dynamic {@close_button} />
    </div>
    """
  end
end
