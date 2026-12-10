defmodule Systems.License.Reason do
  @moduledoc """
  The reasons `License.Public.check/4` refuses an action with, as the person
  who acts reads them: what is missing (`text/1`) and how the helpdesk can
  help (`help/1`).
  """
  use Gettext, backend: MicaWeb.Gettext

  alias Systems.License

  @type t ::
          :no_research_institute
          | {:no_license, License.Model.license()}
          | {:license_ended, License.Model.license()}

  @doc "What is missing, in one short sentence."
  def text(:no_research_institute), do: dgettext("eyra-license", "reason.no_research_institute")
  def text({:no_license, :publish}), do: dgettext("eyra-license", "reason.no_license.publish")
  def text({:no_license, :pay_in}), do: dgettext("eyra-license", "reason.no_license.pay_in")

  def text({:license_ended, :publish}),
    do: dgettext("eyra-license", "reason.license_ended.publish")

  def text({:license_ended, :pay_in}), do: dgettext("eyra-license", "reason.license_ended.pay_in")

  @doc "What to ask the helpdesk for, when `reason` is the only one."
  def help(:no_research_institute), do: dgettext("eyra-license", "help.no_research_institute")
  def help({:no_license, _license}), do: dgettext("eyra-license", "help.no_license")
  def help({:license_ended, _license}), do: dgettext("eyra-license", "help.license_ended")

  @doc "What to ask the helpdesk for, when there are several reasons."
  def help_several, do: dgettext("eyra-license", "help.several")
end
