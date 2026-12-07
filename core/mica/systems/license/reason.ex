defmodule Systems.License.Reason do
  @moduledoc """
  The reasons `License.Public.check/4` refuses an action with, as the person
  who acts reads them: what is missing and who can help.
  """
  use Gettext, backend: MicaWeb.Gettext

  alias Systems.License
  alias Systems.Pool

  @type t ::
          :no_research_institute
          | {:no_license, License.Model.license()}
          | {:license_ended, License.Model.license()}
          | {:not_on_researcher_list, %Pool.Model{}}
          | {:no_pool_manager, %Pool.Model{}}

  @doc "What is missing, and who can help."
  def text(:no_research_institute),
    do: dgettext("eyra-license", "reason.no_research_institute")

  def text({:no_license, license}),
    do: dgettext("eyra-license", "reason.no_license", license: License.NextActions.name(license))

  def text({:license_ended, license}),
    do:
      dgettext("eyra-license", "reason.license_ended", license: License.NextActions.name(license))

  def text({:not_on_researcher_list, %Pool.Model{} = pool}),
    do: dgettext("eyra-license", "reason.not_on_researcher_list", pool: Pool.Model.title(pool))

  def text({:no_pool_manager, %Pool.Model{} = pool}),
    do: dgettext("eyra-license", "reason.no_pool_manager", pool: Pool.Model.title(pool))
end
