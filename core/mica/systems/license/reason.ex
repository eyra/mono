defmodule Systems.License.Reason do
  @moduledoc """
  The reasons `License.Public.check/4` refuses an action with, as the person
  who acts reads them: what is missing and who can help.
  """
  use Gettext, backend: MicaWeb.Gettext

  alias Systems.License

  @type t ::
          :no_research_institute
          | {:no_license, License.Model.license()}
          | {:license_ended, License.Model.license()}

  @doc "What is missing, and who can help."
  def text(:no_research_institute),
    do: dgettext("eyra-license", "reason.no_research_institute")

  def text({:no_license, license}),
    do: dgettext("eyra-license", "reason.no_license", license: License.NextActions.name(license))

  def text({:license_ended, license}),
    do:
      dgettext("eyra-license", "reason.license_ended", license: License.NextActions.name(license))

  @doc "Whether support helps with `reason`, through the helpdesk page."
  def helpdesk?(:no_research_institute), do: true
  def helpdesk?({:no_license, _license}), do: true
  def helpdesk?({:license_ended, _license}), do: true
end
