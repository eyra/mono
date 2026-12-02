defmodule Systems.Content.PublishBlockedView do
  @moduledoc """
  The dialog shown when publishing is refused: every reason
  `License.Public.check/4` gave, each with who can help.
  """
  use MicaWeb, :live_component_fabric

  alias Frameworks.Pixel.AlertBanner
  alias Frameworks.Pixel.Button
  alias Frameworks.Pixel.Text
  alias Systems.License

  @impl true
  def update(%{reasons: reasons}, socket) do
    {:ok, socket |> assign(reasons: reasons, helpdesk_button: helpdesk_button())}
  end

  defp helpdesk_button do
    %{
      action: %{type: :redirect, to: ~m"/support/helpdesk"},
      face: %{
        type: :plain,
        icon: :forward,
        label: dgettext("eyra-nextaction", "license.helpdesk.cta")
      },
      testid: "publish-helpdesk-button"
    }
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div data-testid="publish-blocked">
      <Text.title2><%= dgettext("eyra-content", "publish.blocked.title") %></Text.title2>
      <div class="flex flex-col gap-2 mb-6">
        <%= for reason <- @reasons do %>
          <AlertBanner.warning class="h-auto min-h-[40px] py-3 justify-start text-left">
            <span data-testid="publish-blocked-reason"><%= License.Reason.text(reason) %></span>
          </AlertBanner.warning>
        <% end %>
      </div>
      <Button.dynamic {@helpdesk_button} />
    </div>
    """
  end
end
