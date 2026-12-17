defmodule Systems.License.NextActions.SwitchedOff do
  @moduledoc """
  The To-do that tells a user support switched off one of their licenses.
  Its text doesn't say why: as the ended To-do, that the license ended on
  the day support switched it off (`"switched_off_on"`; a To-do told before
  it carried the day says so without a date), what is refused now, that
  running studies keep running, and to contact the helpdesk to arrange a new
  license (`NextActions.ended_description/2`).
  """
  @behaviour Systems.NextAction.ViewModel
  use MicaWeb, :verified_routes
  use Gettext, backend: MicaWeb.Gettext

  alias Systems.License.NextActions
  alias Systems.Notify

  @impl Systems.NextAction.ViewModel
  def to_view_model(_count, params) do
    license = NextActions.license(params)

    %{
      title: title(license),
      description: NextActions.ended_description(license, params["switched_off_on"]),
      cta_label: dgettext("eyra-nextaction", "license.helpdesk.cta"),
      cta_action: Notify.Public.open_action(params, ~m"/support/helpdesk")
    }
  end

  defp title(:publish), do: dgettext("eyra-nextaction", "license.switched_off.publish.title")
  defp title(:pay_in), do: dgettext("eyra-nextaction", "license.switched_off.pay_in.title")
end
