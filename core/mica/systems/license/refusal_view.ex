defmodule Systems.License.RefusalView do
  @moduledoc """
  The dialog shown when `License.Public.check/4` refuses an action: a short
  title per action, the reason as body text with what to ask the helpdesk
  for (several reasons as bullets, with one helpdesk line), and the way to
  the helpdesk.

  While it is open, the page runs the check again when it is updated
  (`recheck/1`): when support or a pool manager changes a condition, the
  dialog shows the reasons that are left, or closes when none are
  (UC-LINK-03 A2).
  """
  use MicaWeb, :live_component_fabric

  alias Frameworks.Pixel.Button
  alias Frameworks.Pixel.Text
  alias Systems.License

  @doc "Shows the dialog for `action` on `target`, refused with `reasons`."
  def show(%{assigns: %{fabric: fabric}} = socket, action, target, reasons) do
    child =
      Fabric.prepare_child(fabric, :license_refusal, __MODULE__, %{
        action: action,
        target: target,
        reasons: reasons
      })

    socket
    |> Fabric.add_child(child)
    |> Fabric.ModalController.show_modal(:license_refusal, :compact)
  end

  @doc """
  Runs the check of the dialog open on the page again, for the signed-in
  user: shows the reasons that are left, or closes the dialog when the action
  may go ahead now. The researcher then does the action again; nothing goes
  ahead by itself. Without this dialog open it changes nothing.

  The page handles the change as it handles the `show_modal` and
  `hide_modal` events of its children (`Fabric.ModalPresenter`), within this
  update, so it renders the new state at once.
  """
  def recheck(
        %{
          assigns: %{
            current_user: user,
            fabric_modal:
              %{
                live_component:
                  %{
                    ref: %{module: __MODULE__},
                    params: %{action: action, target: target, reasons: shown}
                  } = child
              } = modal
          },
          view: page
        } = socket
      ) do
    case License.Public.check(user, action, target) do
      {:ok, _grounds} ->
        {:noreply, socket} = page.handle_event("hide_modal", %{live_component: child}, socket)
        socket

      {:error, ^shown} ->
        socket

      {:error, reasons} ->
        {:noreply, socket} =
          page.handle_event(
            "show_modal",
            put_in(modal.live_component.params.reasons, reasons),
            socket
          )

        socket
    end
  end

  def recheck(socket), do: socket

  @impl true
  def update(%{action: action, reasons: reasons}, socket) do
    {:ok,
     socket
     |> assign(
       title: title(action),
       testid: testid(action),
       reasons: reasons,
       helpdesk_button: helpdesk_button(action)
     )}
  end

  # The advert's Publish puts it online in its pool: the dialog is the publish one.
  defp title(:publish), do: dgettext("eyra-license", "refusal.title.publish")
  defp title(:advert_online), do: title(:publish)
  defp title(:pay_in), do: dgettext("eyra-license", "refusal.title.pay_in")

  defp testid(:publish), do: "publish"
  defp testid(:advert_online), do: testid(:publish)
  defp testid(:pay_in), do: "pay-in"

  defp helpdesk_button(action) do
    %{
      action: %{type: :redirect, to: ~m"/support/helpdesk"},
      face: %{
        type: :plain,
        icon: :forward,
        label: dgettext("eyra-nextaction", "license.helpdesk.cta")
      },
      testid: "#{testid(action)}-helpdesk-button"
    }
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div data-testid={"#{@testid}-blocked"}>
      <Text.title2 testid={"#{@testid}-blocked-title"}><%= @title %></Text.title2>
      <div class="mb-6">
        <Text.body>
          <%= case @reasons do %>
            <% [reason] -> %>
              <p>
                <span data-testid={"#{@testid}-blocked-reason"}><%= License.Reason.text(reason) %></span> <span data-testid={"#{@testid}-blocked-help"}><%= License.Reason.help(reason) %></span>
              </p>
            <% reasons -> %>
              <ul class="list-disc pl-6 mb-2">
                <%= for reason <- reasons do %>
                  <li data-testid={"#{@testid}-blocked-reason"}><%= License.Reason.text(reason) %></li>
                <% end %>
              </ul>
              <p data-testid={"#{@testid}-blocked-help"}><%= License.Reason.help_several() %></p>
          <% end %>
        </Text.body>
      </div>
      <Button.dynamic {@helpdesk_button} />
    </div>
    """
  end
end
