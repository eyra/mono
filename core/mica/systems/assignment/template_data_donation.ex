defmodule Systems.Assignment.TemplateDataDonation do
  alias Systems.Assignment
  alias Systems.Workflow
  alias Frameworks.Builder
  defstruct [:id]

  defimpl Assignment.Template do
    use Gettext, backend: MicaWeb.Gettext
    alias Systems.Assignment

    def title(t), do: Assignment.Templates.translate(t.id)

    def tabs(_t) do
      [
        import: nil,
        criteria: nil,
        settings: {
          dgettext("eyra-assignment", "tabbar.item.settings"),
          Assignment.Template.Flags.Settings.new(
            opt_in: [
              :branding,
              :information,
              :privacy,
              :consent,
              :helpdesk,
              :affiliate
            ]
          )
        },
        workflow: {
          dgettext("eyra-assignment", "tabbar.item.workflow"),
          Assignment.Template.Flags.Workflow.new()
        },
        participants: {
          dgettext("eyra-assignment", "tabbar.item.participants"),
          Assignment.Template.Flags.Participants.new(
            opt_in: [
              :expected,
              :language,
              :affiliate
            ]
          )
        },
        affiliate: {
          dgettext("eyra-assignment", "tabbar.item.affiliate"),
          Assignment.Template.Flags.Affiliate.new()
        },
        monitor: {
          dgettext("eyra-assignment", "tabbar.item.monitor"),
          Assignment.Template.Flags.Monitor.new()
        }
      ]
    end

    def runtime_config(_t), do: %Assignment.RuntimeConfig{done_button_requires_redirect?: true}

    def currency(_t), do: :EUR

    def audience(_t), do: Frameworks.Audience.everyone()

    def workflow_config(_t),
      do: %Workflow.Config{
        singleton?: false,
        library: %Builder.LibraryModel{
          items: [
            %Builder.LibraryItemModel{
              id: :manual,
              type: :manual_tool,
              title: Assignment.WorkflowItemSpecials.translate(:manual),
              description: dgettext("eyra-assignment", "workflow_item.manual.description"),
              required?: false
            },
            %Builder.LibraryItemModel{
              id: :donate,
              type: :feldspar_tool,
              title: Assignment.WorkflowItemSpecials.translate(:donate),
              description: dgettext("eyra-assignment", "workflow_item.donate.description")
            },
            %Builder.LibraryItemModel{
              id: :questionnaire,
              type: :alliance_tool,
              title: Assignment.WorkflowItemSpecials.translate(:questionnaire),
              description: dgettext("eyra-assignment", "workflow_item.questionnaire.description")
            },
            %Builder.LibraryItemModel{
              id: :request_manual,
              type: :document_tool,
              title: Assignment.WorkflowItemSpecials.translate(:request_manual),
              description: dgettext("eyra-assignment", "workflow_item.request.description"),
              required?: false
            },
            %Builder.LibraryItemModel{
              id: :download_manual,
              type: :document_tool,
              title: Assignment.WorkflowItemSpecials.translate(:download_manual),
              description: dgettext("eyra-assignment", "workflow_item.download.description"),
              required?: false
            }
          ]
        },
        initial_items: []
      }
  end
end
