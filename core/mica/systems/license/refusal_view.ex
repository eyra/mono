defmodule Systems.License.RefusalView do
  @moduledoc """
  The dialog shown when `License.Public.check/4` refuses an action: a short
  title per action, the reason as body text with what to ask the helpdesk
  for (several reasons as bullets, with one helpdesk line), and the way to
  the helpdesk.
  """
  use MicaWeb, :live_component_fabric

  alias Frameworks.Pixel.Button
  alias Frameworks.Pixel.Text
  alias Systems.License

  @doc "Shows the dialog for `action`, refused with `reasons`."
  def show(%{assigns: %{fabric: fabric}} = socket, action, reasons) do
    child =
      Fabric.prepare_child(fabric, :license_refusal, __MODULE__, %{
        action: action,
        reasons: reasons
      })

    socket
    |> Fabric.add_child(child)
    |> Fabric.ModalController.show_modal(:license_refusal, :compact)
  end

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
