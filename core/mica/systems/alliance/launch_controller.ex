defmodule Systems.Alliance.LaunchController do
  @moduledoc """
  Starts a participant's task at its Alliance: signs a launch token at the moment of the
  click and redirects the browser to the Alliance's launch URL with it (contract §3).

  A task that already ended, a user who isn't a participant of the task's assignment, or
  one who didn't sign in with the Alliance's own sign-in gets the "task unavailable" page.
  """
  use MicaWeb,
      {:controller, [formats: [:html], layouts: [html: MicaWeb.Layouts], namespace: MicaWeb]}

  alias Mica.Repo
  alias Systems.Alliance
  alias Systems.Assignment
  alias Systems.Crew

  def launch(%{assigns: %{current_user: user}} = conn, %{"tool_id" => tool_id}) do
    with {id, ""} <- Integer.parse(tool_id),
         %Alliance.ToolModel{alliance: %Alliance.Model{}} = tool <- tool(id),
         %Crew.TaskModel{} = task <- Assignment.Public.participant_task(tool, user),
         {:ok, url} <- Alliance.Public.launch(tool, task, user, context()) do
      Crew.Public.start_task(task)
      redirect(conn, external: url)
    else
      _ -> Assignment.ErrorHTML.task_unavailable(conn)
    end
  end

  defp tool(id) do
    case Alliance.Public.get_tool(id) do
      %Alliance.ToolModel{} = tool -> Repo.preload(tool, :alliance)
      nil -> nil
    end
  end

  defp context do
    issuer = Mica.SaaS.endpoint().url()
    %{issuer: issuer, return_url: issuer <> ~m"/alliance/return"}
  end
end
