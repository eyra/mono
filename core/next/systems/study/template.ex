defmodule Next.Systems.Study.Template do
  @moduledoc """
  The settings every study template shares: a questionnaire assignment as in the
  Questionnaire template (`Systems.Assignment.TemplateQuestionnaire`), whose
  participants a panel provisions on the assignment itself (panel CSV import,
  `Systems.Assignment.PanelImport`), so without a pool, recruitment link,
  paid slots or Contributions tab.

  The workflow library offers the questionnaire block, and after it the template's
  own survey-host blocks (`survey_host_blocks`, made with
  `Systems.Alliance.Public.library_item/3`): each names the Alliance it launches at by
  its key, and gives its own title and text, never the Alliance's name. The CMS shows
  such a block only to a member of that Alliance's organisation
  (`Systems.Assignment.Private.workflow_config/2`). Only the Participants flag
  `:panel_import` offers the panel CSV import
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
        Assignment.Template.Flags.Workflow.new()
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

  def workflow_config(survey_host_blocks) do
    %Workflow.Config{
      singleton?: false,
      group_enabled?: false,
      library: %Builder.LibraryModel{
        items:
          [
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
          ] ++ survey_host_blocks
      },
      initial_items: []
    }
  end
end
