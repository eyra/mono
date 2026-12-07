defmodule Systems.License.RefusalView do
  @moduledoc """
  The dialog shown when `License.Public.check/4` refuses an action: a title
  per action, every reason it gave, each with who can help, and the way to
  the helpdesk.
  """
  use MicaWeb, :live_component_fabric

  alias Frameworks.Pixel.AlertBanner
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
      <Text.title2><%= @title %></Text.title2>
      <div class="flex flex-col gap-2 mb-6">
        <%= for reason <- @reasons do %>
          <AlertBanner.warning class="h-auto min-h-[40px] py-3 justify-start text-left">
            <span data-testid={"#{@testid}-blocked-reason"}><%= License.Reason.text(reason) %></span>
          </AlertBanner.warning>
        <% end %>
      </div>
      <Button.dynamic {@helpdesk_button} />
    </div>
    """
  end
end
