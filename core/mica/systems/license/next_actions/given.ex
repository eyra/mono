defmodule Systems.License.NextActions.Given do
  @moduledoc "The To-do that tells a user support gave them a license, and until when."
  @behaviour Systems.NextAction.ViewModel
  use MicaWeb, :verified_routes
  use Gettext, backend: MicaWeb.Gettext

  alias Systems.License.NextActions
  alias Systems.Notify

  @impl Systems.NextAction.ViewModel
  def to_view_model(_count, %{"valid_until" => valid_until} = params) do
    license = NextActions.license(params)

    %{
      title: title(license, NextActions.format_date(valid_until)),
      description: description(license),
      cta_label: dgettext("eyra-nextaction", "license.given.cta"),
      cta_action: Notify.Public.open_action(params, ~m"/project")
    }
  end

  defp title(:publish, date),
    do: dgettext("eyra-nextaction", "license.given.publish.title", date: date)

  defp title(:pay_in, date),
    do: dgettext("eyra-nextaction", "license.given.pay_in.title", date: date)

  defp description(:publish), do: dgettext("eyra-nextaction", "license.given.publish.description")
  defp description(:pay_in), do: dgettext("eyra-nextaction", "license.given.pay_in.description")
end
