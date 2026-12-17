defmodule Systems.License.NextActions do
  @moduledoc """
  The To-dos that show the notifications about a user's license
  (`License.Notify`): `Given` when support gives it or gives it again,
  `SwitchedOff` when support switches it off, `Reminder` from 14 days before
  its end date, and `Ended` once its end date has passed. Their params are
  the notification's metadata (`"license"`, `"valid_until"`,
  `"switched_off_on"`). A user has at most one of them per license: each new
  one marks the earlier ones seen (`License.Public.tell_current/3`). Clicking
  the button opens the notification, which marks it seen and clears the
  To-do (`Notify.Public.open_action/2`).
  """
  use Gettext, backend: MicaWeb.Gettext

  alias Systems.License

  @doc "The license of a To-do's params."
  def license(%{"license" => "publish"}), do: :publish
  def license(%{"license" => "pay_in"}), do: :pay_in

  @doc "An end date in a To-do's params, written as `License.Public.format_date/1` does."
  def format_date(iso_date), do: iso_date |> Date.from_iso8601!() |> License.Public.format_date()

  @doc """
  The text of the switched-off and ended To-dos, which don't say why the
  license is off: that it ended on `iso_date` (`nil`: unknown, so without a
  date), what is refused now, that running studies keep running, and to
  contact the helpdesk to arrange a new license.
  """
  def ended_description(:publish, nil),
    do: dgettext("eyra-nextaction", "license.ended.publish.description")

  def ended_description(:pay_in, nil),
    do: dgettext("eyra-nextaction", "license.ended.pay_in.description")

  def ended_description(:publish, iso_date),
    do:
      dgettext("eyra-nextaction", "license.ended.publish.dated_description",
        date: format_date(iso_date)
      )

  def ended_description(:pay_in, iso_date),
    do:
      dgettext("eyra-nextaction", "license.ended.pay_in.dated_description",
        date: format_date(iso_date)
      )
end
