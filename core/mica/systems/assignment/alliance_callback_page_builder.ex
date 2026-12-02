defmodule Systems.Assignment.AllianceCallbackPageBuilder do
  use Gettext, backend: MicaWeb.Gettext

  use Mica, :auth
  alias Phoenix.LiveView

  alias Systems.Account

  alias Systems.{
    Assignment,
    Workflow,
    Alliance
  }

  def view_model(
        %Alliance.ToolModel{id: id} = tool,
        %{current_user: user} = _assigns
      ) do
    %{title: title} = Workflow.Public.get_item_by_tool!(:alliance_tool_id, tool.id)
    assignment = Assignment.Public.get_by_tool(tool, [:crew])
    state = state(assignment, user)

    %{
      id: id,
      title: title_for(state, title),
      state: state,
      hero_title: dgettext("link-questionnaire", "task.hero.title"),
      call_to_action: forward_call_to_action(user)
    }
  end

  defp state(%{crew: crew} = assignment, user) do
    if Assignment.Public.member?(assignment, user) do
      :participant
    else
      if auth_module().user_has_role?(user, crew, :tester) do
        :tester
      else
        :expired
      end
    end
  end

  defp title_for(:expired, _title), do: nil
  defp title_for(_state, title), do: title

  defp forward_call_to_action(user) do
    %{
      label: Account.Public.start_page_title(user),
      target: %{type: :event, value: "forward"},
      handle: &handle_forward/1
    }
  end

  def handle_forward(%{assigns: %{current_user: user}} = socket) do
    LiveView.push_navigate(socket, to: Account.Public.start_page_path(user))
  end
end
