defmodule Systems.License.NextActions.Ended do
  @moduledoc """
  The To-do once a license's end date has passed: which license ended and
  when, what is refused now, that running studies keep running, and to
  contact the helpdesk to arrange a new license
  (`NextActions.ended_description/2`). It replaces the reminder.
  """
  @behaviour Systems.NextAction.ViewModel
  use MicaWeb, :verified_routes
  use Gettext, backend: MicaWeb.Gettext

  alias Systems.License.NextActions
  alias Systems.Notify

  @impl Systems.NextAction.ViewModel
  def to_view_model(_count, %{"valid_until" => valid_until} = params) do
    license = NextActions.license(params)

    %{
      title: title(license),
      description: NextActions.ended_description(license, valid_until),
      cta_label: dgettext("eyra-nextaction", "license.helpdesk.cta"),
      cta_action: Notify.Public.open_action(params, ~m"/support/helpdesk")
    }
  end

  defp title(:publish), do: dgettext("eyra-nextaction", "license.ended.publish.title")
  defp title(:pay_in), do: dgettext("eyra-nextaction", "license.ended.pay_in.title")
end
