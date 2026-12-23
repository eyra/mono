defmodule Next.Systems.Study.CenterdataTemplate do
  @moduledoc """
  The Centerdata study (UC-SENSE-11): for every user whose account is linked to
  the Centerdata sign-in (`:centerdata`), whatever their organisation (Melle,
  11 Dec 2026). Settings: `Next.Systems.Study.Template`.
  """
  @behaviour Systems.Assignment.TemplateExtension

  defstruct [:id]

  @impl true
  def id, do: :centerdata_study

  @impl true
  def enabled?, do: true

  @impl true
  def tool_description(_special), do: nil

  defimpl Systems.Assignment.Template do
    use Gettext, backend: MicaWeb.Gettext

    alias Next.Systems.Study

    def title(_t), do: dgettext("eyra-study", "centerdata.title")
    def tabs(_t), do: Study.Template.tabs()
    # Centerdata's Quest
    def workflow_config(_t) do
      Study.Template.workflow_config([
        Systems.Alliance.Public.library_item(
          "centerdata-quest",
          dgettext("eyra-study", "centerdata.survey_host.title"),
          dgettext("eyra-study", "centerdata.survey_host.description")
        )
      ])
    end

    def runtime_config(_t), do: Study.Template.runtime_config()
    def currency(_t), do: Study.Template.currency()
    def audience(_t), do: Frameworks.Audience.new(identity_provider: :centerdata)
  end
end
