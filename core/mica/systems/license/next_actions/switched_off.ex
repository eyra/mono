defmodule Systems.License.NextActions.SwitchedOff do
  @moduledoc """
  The To-do that tells a user support switched off one of their licenses:
  that support switched it off and on which day (`"switched_off_on"`; a
  To-do told before it carried the day says so without it), what is refused
  now, that running studies keep running, and to ask the helpdesk to switch
  it back on.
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
      description: description(license, params),
      cta_label: dgettext("eyra-nextaction", "license.helpdesk.cta"),
      cta_action: Notify.Public.open_action(params, ~m"/support/helpdesk")
    }
  end

  defp title(:publish), do: dgettext("eyra-nextaction", "license.switched_off.publish.title")
  defp title(:pay_in), do: dgettext("eyra-nextaction", "license.switched_off.pay_in.title")

  defp description(license, %{"switched_off_on" => switched_off_on}) do
    date = NextActions.format_date(switched_off_on)

    dgettext("eyra-nextaction", "license.switched_off.on_date", date: date) <>
      " " <> consequence(license)
  end

  defp description(license, _params) do
    dgettext("eyra-nextaction", "license.switched_off.no_date") <> " " <> consequence(license)
  end

  defp consequence(:publish),
    do: dgettext("eyra-nextaction", "license.switched_off.publish.description")

  defp consequence(:pay_in),
    do: dgettext("eyra-nextaction", "license.switched_off.pay_in.description")
end
