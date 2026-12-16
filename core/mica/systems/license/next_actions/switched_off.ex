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

  defp description(license, %{"switched_off_on" => switched_off_on}),
    do: dated_description(license, NextActions.format_date(switched_off_on))

  defp description(:publish, _params),
    do: dgettext("eyra-nextaction", "license.switched_off.publish.description")

  defp description(:pay_in, _params),
    do: dgettext("eyra-nextaction", "license.switched_off.pay_in.description")

  defp dated_description(:publish, date),
    do: dgettext("eyra-nextaction", "license.switched_off.publish.dated_description", date: date)

  defp dated_description(:pay_in, date),
    do: dgettext("eyra-nextaction", "license.switched_off.pay_in.dated_description", date: date)
end
