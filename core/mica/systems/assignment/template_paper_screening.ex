defmodule Systems.Assignment.TemplatePaperScreening do
  use Gettext, backend: MicaWeb.Gettext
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
        settings: nil,
        workflow: nil,
        affiliate: nil,
        import: {
          dgettext("eyra-assignment", "tabbar.item.import"),
          Assignment.Template.Flags.Import.new()
        },
        criteria: {
          dgettext("eyra-assignment", "tabbar.item.criteria"),
          Assignment.Template.Flags.Criteria.new()
        },
        participants: {
          dgettext("eyra-assignment", "tabbar.item.reviewers"),
          Assignment.Template.Flags.Participants.new(opt_in: [:invite_participants])
        },
        monitor: {
          dgettext("eyra-assignment", "tabbar.item.monitor"),
          Assignment.Template.Flags.Monitor.new()
        }
      ]
    end

    def runtime_config(_t), do: %Assignment.RuntimeConfig{}

    def currency(_t), do: :EUR

    def audience(_t), do: Frameworks.Audience.everyone()

    def workflow_config(_t),
      do: %Workflow.Config{
        singleton?: true,
        library: %Builder.LibraryModel{
          items: [
            %Builder.LibraryItemModel{
              id: :paper_screening,
              type: :zircon_screening_tool,
              title: Assignment.WorkflowItemSpecials.translate(:paper_screening),
              description:
                dgettext("eyra-assignment", "workflow_item.paper_screening.description")
            }
          ]
        },
        initial_items: [:paper_screening]
      }
  end
end
