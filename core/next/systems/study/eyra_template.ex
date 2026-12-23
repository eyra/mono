defmodule Next.Systems.Study.EyraTemplate do
  @moduledoc """
  The Eyra study, for Eyra's own studies and tests: for the members of the Eyra
  organisation, the one whose identifier is `["eyra"]` (Melle, 11 Dec 2026). The
  `eyra` profile plays no part: it never gates access. Settings:
  `Next.Systems.Study.Template`.
  """
  @behaviour Systems.Assignment.TemplateExtension

  defstruct [:id]

  @impl true
  def id, do: :eyra_study

  @impl true
  def enabled?, do: true

  @impl true
  def tool_description(_special), do: nil

  defimpl Systems.Assignment.Template do
    use Gettext, backend: MicaWeb.Gettext

    alias Next.Systems.Study

    def title(_t), do: dgettext("eyra-study", "eyra.title")
    def tabs(_t), do: Study.Template.tabs()
    # Eyra's test survey host (github.com/eyra/reference): the participant flow end to end
    def workflow_config(_t) do
      Study.Template.workflow_config([
        Systems.Alliance.Public.library_item(
          "eyra-reference",
          dgettext("eyra-study", "eyra.survey_host.title"),
          dgettext("eyra-study", "eyra.survey_host.description")
        )
      ])
    end

    def runtime_config(_t), do: Study.Template.runtime_config()
    def currency(_t), do: Study.Template.currency()
    def audience(_t), do: Frameworks.Audience.new(org_member: :eyra)
  end
end
