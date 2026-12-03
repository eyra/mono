defmodule Systems.Alliance.CallbackPage do
  @moduledoc """
  The redirect page to complete a task
  """
  use Systems.Content.Composer, :live_workspace

  alias Frameworks.Pixel.Text
  alias Frameworks.Pixel.Button

  alias Systems.{
    Assignment,
    Alliance
  }

  @impl true
  def get_model(%{"id" => id}, _session, _socket) do
    Alliance.Public.get_tool!(id)
  end

  # A task at an Alliance comes back through `/alliance/return` with a signed result; this
  # page of the plain questionnaire link doesn't apply to it and only shows the assignment
  @impl true
  def mount(
        _params,
        _session,
        %{assigns: %{model: %Alliance.ToolModel{alliance_id: alliance_id} = tool}} = socket
      )
      when not is_nil(alliance_id) do
    %Assignment.Model{id: id} = Assignment.Public.get_by_tool(tool)
    {:ok, push_navigate(socket, to: ~m"/assignment/#{id}")}
  end

  def mount(_params, _session, socket) do
    {
      :ok,
      socket
      |> assign(active_menu_item: nil)
      |> activate_participant_task()
    }
  end

  defp activate_participant_task(
         %{assigns: %{vm: %{state: :participant}, model: model, current_user: user}} = socket
       ) do
    Assignment.Public.complete_task(model, user)
    socket
  end

  defp activate_participant_task(socket), do: socket

  @impl true
  def handle_event(
        "call-to-action",
        _params,
        %{
          assigns: %{
            vm: %{call_to_action: %{handle: handle}}
          }
        } = socket
      ) do
    {:noreply, handle.(socket)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.live_workspace title={@vm.hero_title} menus={@menus} modal={@modal} socket={@socket}>
      <Area.content>
        <Margin.y id={:page_top} />
        <%= if @vm.title do %>
          <Text.title1><%= @vm.title %></Text.title1>
          <.spacing value="M" />
        <% end %>
        <%= if @vm.state == :expired do %>
          <div>
            <Text.title3><%= dgettext("eyra-crew", "task.expired.subtitle") %></Text.title3>
            <.spacing value="M" />
            <Text.body_large><%= dgettext("eyra-crew", "task.expired.text") %></Text.body_large>
          </div>
        <% end %>

        <%= if @vm.state == :tester do %>
          <div>
            <Text.title3><%= dgettext("eyra-crew", "tester.completed.subtitle") %></Text.title3>
            <.spacing value="M" />
            <Text.body_large><%= dgettext("eyra-crew", "tester.completed.text") %></Text.body_large>
          </div>
        <% end %>

        <%= if @vm.state == :participant do %>
          <div>
            <Text.title3><%= dgettext("eyra-crew", "task.completed.title") %></Text.title3>
            <.spacing value="M" />
            <Text.body_large><%= dgettext("eyra-crew", "task.completed.message.part1") %></Text.body_large>
            <.spacing value="XS" />
            <Text.body_large><%= dgettext("eyra-crew", "task.completed.message.part2") %></Text.body_large>
          </div>
        <% end %>

        <.spacing value="L" />
        <Button.primary_live_view label={@vm.call_to_action.label} event="call-to-action" />
      </Area.content>
    </.live_workspace>
    """
  end
end
