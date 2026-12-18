defmodule Systems.Feldspar.ToolView do
  use MicaWeb, :modal_live_view
  use Frameworks.Pixel

  require Logger

  alias Frameworks.Pixel.Logo
  alias Frameworks.Pixel.Spinner
  alias Systems.Assignment
  alias Systems.Feldspar
  alias Systems.NextAction
  alias Systems.Workflow

  def dependencies(),
    do: [
      :title,
      :icon,
      :tool_ref,
      :current_user,
      :assignment_id,
      :participant,
      :workflow_item_id,
      :recovery,
      :description
    ]

  def get_model(:not_mounted_at_router, _session, %{assigns: %{tool_ref: tool_ref}}) do
    Workflow.ToolRefModel.tool(tool_ref)
  end

  @impl true
  def mount(:not_mounted_at_router, _session, socket) do
    {:ok,
     assign(socket,
       started: false,
       loading: false,
       initialized: false,
       unfinished_attempt?: false,
       recovery_checked: false,
       preparing: false,
       exited: false,
       attempt_id: nil,
       platform: platform(socket),
       reported?: false
     )}
  end

  # Optional, so not a dependency: a nested view can't read the user agent, so the host
  # passes its class (`MicaWeb.Live.Hook.Platform`)
  defp platform(%{assigns: %{live_context: %{data: %{platform: platform}}}})
       when not is_nil(platform),
       do: platform

  defp platform(_socket), do: :unknown

  @impl true
  def handle_view_model_updated(%{assigns: %{vm: %{error: error}}} = socket)
      when not is_nil(error) do
    socket |> Frameworks.Pixel.Flash.put_error(error)
  end

  def handle_view_model_updated(socket) do
    socket
  end

  @impl true
  def handle_event("feldspar_recovery_checked", %{"unfinished" => unfinished}, socket) do
    socket =
      if socket.assigns.started do
        socket
      else
        socket
        |> assign(recovery_checked: true, unfinished_attempt?: unfinished == true)
        |> update_view_model()
        |> maybe_autostart()
      end

    {:noreply, socket}
  end

  # Once per page: a reload shows Report again, and the rate limit counts the next one
  def handle_event(
        "report",
        _,
        %{assigns: %{recovery: %{report: report}, reported?: false}} = socket
      )
      when is_map(report) do
    %{vm: %{tool: tool}, platform: platform} = socket.assigns

    Assignment.Public.send_participant_report(report, %{
      tool_id: tool.id,
      platform: to_string(platform)
    })

    {:noreply, socket |> assign(reported?: true) |> update_view_model()}
  end

  def handle_event("report", _, socket), do: {:noreply, socket}

  def handle_event("prepare_start", _, socket) do
    {:noreply, prepare_start(socket)}
  end

  def handle_event(
        "start",
        %{"attempt_id" => attempt_id},
        %{assigns: %{preparing: true}} = socket
      ) do
    socket =
      case parse_attempt_id(attempt_id) do
        {:ok, attempt_id} -> start_attempt(socket, attempt_id)
        _ -> cancel_preparation(socket)
      end

    {:noreply, update_view_model(socket)}
  end

  def handle_event("start", _, socket), do: {:noreply, socket}

  def handle_event("tool_initialized", _, socket) do
    socket =
      socket
      |> assign(initialized: true, loading: false)
      |> update_view_model()

    {:noreply, socket}
  end

  @impl true
  def handle_event("feldspar_event", _, %{assigns: %{started: false}} = socket),
    do: {:noreply, socket}

  def handle_event("feldspar_event", _, %{assigns: %{exited: true}} = socket),
    do: {:noreply, socket}

  def handle_event("feldspar_event", event, socket) do
    {:noreply, handle_feldspar_event(socket, event)}
  end

  # The host already showed the start screen (e.g. a task intro on the page)
  defp maybe_autostart(%{assigns: %{vm: %{autostart?: true}}} = socket), do: prepare_start(socket)
  defp maybe_autostart(socket), do: socket

  defp prepare_start(socket) do
    cond do
      socket.assigns.started or socket.assigns.preparing or
          not socket.assigns.recovery_checked ->
        socket

      socket.assigns.vm.error ->
        Frameworks.Pixel.Flash.put_error(socket, socket.assigns.vm.error)

      true ->
        socket
        |> assign(preparing: true)
        |> update_view_model()
        |> push_event("feldspar:prepare", %{id: socket.assigns.vm.recovery_id})
    end
  end

  defp parse_attempt_id(attempt_id) do
    Ecto.UUID.cast(attempt_id)
  end

  defp start_attempt(socket, attempt_id) do
    assign(socket,
      started: true,
      loading: true,
      initialized: false,
      preparing: false,
      exited: false,
      attempt_id: attempt_id
    )
  end

  defp cancel_preparation(socket) do
    assign(socket, preparing: false)
  end

  defp handle_feldspar_event(
         socket,
         %{
           "__type__" => "CommandSystemExit",
           "code" => code,
           "info" => info
         }
       ) do
    if code == 0 do
      socket
      |> assign(exited: true)
      |> warn_if_no_donation()
      |> publish_event(:tool_completed)
    else
      Frameworks.Pixel.Flash.put_info(
        socket,
        "Application stopped unexpectedly [#{code}]: #{info}"
      )
    end
  end

  defp handle_feldspar_event(socket, %{
         "__type__" => "CommandSystemEvent",
         "name" => "initialized"
       }) do
    socket
    |> assign(initialized: true, loading: false)
    |> update_view_model()
    |> publish_event(:tool_initialized)
  end

  defp handle_feldspar_event(socket, %{"__type__" => type}) do
    socket |> Frameworks.Pixel.Flash.put_error("Unsupported event " <> type)
  end

  defp handle_feldspar_event(socket, _) do
    socket |> Frameworks.Pixel.Flash.put_error("Unsupported event")
  end

  defp warn_if_no_donation(
         %{
           assigns: %{
             assignment_id: assignment_id,
             workflow_item_id: workflow_item_id,
             current_user: user,
             platform: platform
           }
         } = socket
       ) do
    Feldspar.Public.warn_if_no_donation(assignment_id, workflow_item_id, user, platform)
    socket
  end

  defp modal_id(%{live_nest: %{modal: %{element: %{id: id}}}}), do: id
  defp modal_id(_), do: nil

  @impl true
  def render(assigns) do
    ~H"""
      <div
        id={@vm.recovery_id}
        phx-hook="FeldsparRecovery"
        data-recovery-scope={@vm.recovery_scope}
        data-recovery-on-entry={@vm.recovery_on_entry}
        data-modal-id={modal_id(assigns)}
        class="relative w-full h-full"
        data-testid="feldspar-tool-view"
      >
        <%= if @started and @vm.app_view do %>
          <%!-- While starting, keep the app full size in the viewport and only make it
          transparent: browsers stop rendering cross-site iframes that are display:none,
          visibility:hidden or zero-sized, and legacy apps only announce that they are
          listening through a resize. --%>
          <div
            data-testid="app-container"
            inert={not @initialized}
            class={"w-full h-full #{if not @vm.fill?, do: "pt-2 sm:pt-4"} #{if @initialized, do: "block", else: "opacity-0 pointer-events-none absolute inset-0 overflow-hidden"}"}
          >
            <.element {Map.from_struct(@vm.app_view)} socket={@socket} />
          </div>
        <% end %>
        <div
          data-testid="start-container"
          class={"w-full h-full flex-col items-center gap-8 py-8 #{if @started and @initialized, do: "hidden", else: "flex"}"}
        >
          <div :if={@vm.recovery} class="w-full" data-testid="feldspar-recovery">
            <Area.page>
              <div class="mx-auto max-w-4xl">
                <NextAction.View.highlight :if={@vm.recovery[:cta_action]} {@vm.recovery} />
                <div
                  :if={is_nil(@vm.recovery[:cta_action])}
                  class="p-4 md:p-6 rounded-md bg-successlight"
                  role="status"
                  data-testid="feldspar-recovery-reported"
                >
                  <div class="font-title6 text-title6 md:font-title5 md:text-title5 text-grey1 mb-2 break-words">
                    <%= @vm.recovery.title %>
                  </div>
                  <div class="text-bodysmall md:text-bodymedium font-body text-grey1 break-words">
                    <%= @vm.recovery.description %>
                  </div>
                </div>
              </div>
            </Area.page>
          </div>
          <div :if={@vm.autostart?} class="w-full flex-1 flex flex-col items-center justify-center" data-testid="feldspar-autostart">
            <Spinner.static size="w-8 h-8" color="primary" />
          </div>
          <div :if={not @vm.autostart?} class="w-full flex-1 flex flex-col items-center justify-center">
            <Area.sheet>
              <div class="flex flex-col gap-8 items-center px-8">
                <div>
                  <%= if @vm.icon do %>
                    <Logo.platform platform={@vm.icon} variant={:square} class="w-24 h-24" />
                  <% end %>
                </div>
                <Text.title2 align="text-center" margin=""><%= @vm.title %></Text.title2>
                <Text.body align="text-center"><%= @vm.description %></Text.body>
                <.wrap>
                  <Button.dynamic {@vm.button} />
                </.wrap>
              </div>
            </Area.sheet>
          </div>
        </div>
      </div>
    """
  end
end
