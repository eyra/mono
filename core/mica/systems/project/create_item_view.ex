defmodule Systems.Project.CreateItemView do
  use MicaWeb, :live_component_fabric

  import MicaWeb.UI.Dialog

  alias Frameworks.Pixel.Flash
  alias Frameworks.Pixel.Selector

  alias Systems.Project

  # Initial Update
  @impl true
  def update(%{id: id, node: node, user: user}, socket) do
    title = dgettext("eyra-project", "create.item.title")

    {
      :ok,
      socket
      |> assign(id: id, node: node, user: user, title: title)
      |> init_templates()
      |> compose_child(:template_selector)
      |> init_buttons()
    }
  end

  @impl true
  def compose(:template_selector, %{template_labels: items}) do
    %{
      module: Selector,
      params: %{
        items: items,
        type: :radio,
        optional?: false
      }
    }
  end

  defp init_templates(%{assigns: %{user: user}} = socket) do
    socket
    |> assign(
      template_labels: Project.ItemTemplates.labels_for(user),
      selected_template: :empty
    )
  end

  defp init_buttons(%{assigns: %{myself: myself}} = socket) do
    socket
    |> assign(
      buttons: [
        %{
          action: %{type: :send, event: "create_item", target: myself},
          face: %{
            type: :primary,
            label: dgettext("eyra-project", "create_item_popup.create.button")
          },
          testid: "create-item-button"
        }
      ]
    )
  end

  @impl true
  def handle_event("create_item", _, %{assigns: %{selected_template: :empty}} = socket) do
    {:noreply, socket}
  end

  def handle_event("create_item", _, %{assigns: %{selected_template: template}} = socket) do
    case create_item(socket, template) do
      # Refused, for instance because the user was taken off the pool's list
      # after the dialog opened: say so and show what they may choose now.
      {:error, :not_allowed} ->
        {
          :noreply,
          socket
          |> init_templates()
          |> compose_child(:template_selector)
          |> Flash.push_error()
        }

      _ ->
        {:noreply, socket |> send_event(:parent, "saved")}
    end
  end

  @impl true
  def handle_event(
        "active_item_id",
        %{active_item_id: active_item_id, source: %{name: :template_selector}},
        %{assigns: %{template_labels: template_labels}} = socket
      ) do
    # An id that isn't in the list, such as a template left out, selects nothing.
    selected_template =
      case Enum.find(template_labels, &(&1.id == active_item_id)) do
        %{id: id} -> id
        nil -> :empty
      end

    {:noreply, assign(socket, selected_template: selected_template)}
  end

  defp create_item(%{assigns: %{node: node, user: user}}, template) do
    default_name = Project.ItemTemplates.name(template)
    name = Project.Public.new_item_name(node, default_name)
    Project.Assembly.create_item(template, name, node, user)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <.dialog {%{title: @title, buttons: @buttons}}>
        <.child name={:template_selector} fabric={@fabric} />
      </.dialog>
    </div>
    """
  end
end
