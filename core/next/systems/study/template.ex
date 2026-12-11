defmodule Next.Systems.Study.Template do
  @moduledoc """
  The settings every study template shares: a questionnaire assignment as in the
  Questionnaire template (`Systems.Assignment.TemplateQuestionnaire`), whose
  participants a panel provisions on the assignment itself (panel CSV import,
  `Systems.Assignment.PanelImport`), so without a pool, recruitment link,
  paid slots or Contributions tab.

  The workflow library offers the questionnaire block; for a member of an
  organisation with a survey host, the assignment's CMS adds a block per survey host
  after it (`Systems.Alliance.Public.add_library_items/2`). It does so only because
  `tabs/0` opts in with the Workflow flag `:survey_hosts`; without it no template
  offers them (`Systems.Assignment.Private.workflow_config/2`). Likewise only the
  Participants flag `:panel_import` offers the panel CSV import
  (`Systems.Assignment.PanelImport.may_import?/3`).

  A template module implements `Systems.Assignment.TemplateExtension` and delegates
  `Systems.Assignment.Template` to these functions, giving only its title and
  Audience.
  """
  use Gettext, backend: MicaWeb.Gettext

  alias Frameworks.Builder
  alias Systems.Assignment
  alias Systems.Workflow

  def tabs do
    [
      import: nil,
      criteria: nil,
      settings: {
        dgettext("eyra-assignment", "tabbar.item.settings"),
        Assignment.Template.Flags.Settings.new(
          opt_in: [:branding, :information, :privacy, :consent, :helpdesk, :affiliate]
        )
      },
      workflow: {
        dgettext("eyra-assignment", "tabbar.item.workflow"),
        Assignment.Template.Flags.Workflow.new(opt_in: [:survey_hosts])
      },
      participants: {
        dgettext("eyra-assignment", "tabbar.item.participants"),
        Assignment.Template.Flags.Participants.new(opt_in: [:panel_import])
      },
      contributions: nil,
      monitor: {
        dgettext("eyra-assignment", "tabbar.item.monitor"),
        Assignment.Template.Flags.Monitor.new()
      }
    ]
  end

  def runtime_config, do: %Assignment.RuntimeConfig{}

  def currency, do: :EUR

  def workflow_config do
    %Workflow.Config{
      singleton?: false,
      group_enabled?: false,
      library: %Builder.LibraryModel{
        items: [
          %Builder.LibraryItemModel{
            id: :manual,
            type: :manual_tool,
            title: Assignment.WorkflowItemSpecials.translate(:manual),
            description: dgettext("eyra-assignment", "workflow_item.manual.description")
          },
          %Builder.LibraryItemModel{
            id: :questionnaire,
            type: :alliance_tool,
            title: Assignment.WorkflowItemSpecials.translate(:questionnaire),
            description: dgettext("eyra-assignment", "workflow_item.questionnaire.description")
          }
        ]
      },
      initial_items: []
    }
  end
end
