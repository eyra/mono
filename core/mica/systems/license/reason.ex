defmodule Systems.License.Reason do
  @moduledoc """
  The reasons `License.Public.check/4` refuses an action with, as the person
  who acts reads them: what is missing (`text/1`) and who can help with what
  (`help/1`): the helpdesk, or for a researcher list the pool's manager.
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

  @doc "What is missing, in one short sentence."
  def text(:no_research_institute), do: dgettext("eyra-license", "reason.no_research_institute")
  def text({:no_license, :publish}), do: dgettext("eyra-license", "reason.no_license.publish")
  def text({:no_license, :pay_in}), do: dgettext("eyra-license", "reason.no_license.pay_in")

  def text({:license_ended, :publish}),
    do: dgettext("eyra-license", "reason.license_ended.publish")

  def text({:license_ended, :pay_in}), do: dgettext("eyra-license", "reason.license_ended.pay_in")

  def text({:not_on_researcher_list, %Pool.Model{} = pool}),
    do: dgettext("eyra-license", "reason.not_on_researcher_list", pool: Pool.Model.title(pool))

  def text({:no_pool_manager, %Pool.Model{} = pool}),
    do: dgettext("eyra-license", "reason.no_pool_manager", pool: Pool.Model.title(pool))

  @doc "Who to ask, and for what, when `reason` is the only one."
  def help(:no_research_institute), do: dgettext("eyra-license", "help.no_research_institute")
  def help({:no_license, _license}), do: dgettext("eyra-license", "help.no_license")
  def help({:license_ended, _license}), do: dgettext("eyra-license", "help.license_ended")

  def help({:not_on_researcher_list, _pool}),
    do: dgettext("eyra-license", "help.not_on_researcher_list")

  def help({:no_pool_manager, _pool}), do: dgettext("eyra-license", "help.no_pool_manager")

  @doc "What to ask the helpdesk for, when there are several reasons."
  def help_several, do: dgettext("eyra-license", "help.several")
end
