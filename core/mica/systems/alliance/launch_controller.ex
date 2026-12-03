defmodule Systems.Alliance.LaunchController do
  @moduledoc """
  Starts a participant's task at its Alliance: signs a launch token at the moment of the
  click and redirects the browser to the Alliance's launch URL with it (contract §3).

  A session that the Alliance's own sign-in didn't start goes to that sign-in first and
  comes back here. A task that already ended, an assignment that isn't online (except for
  a tester), or a user who isn't a participant of the task's assignment, gets the "task
  unavailable" page.
  """
  use MicaWeb,
      {:controller, [formats: [:html], layouts: [html: MicaWeb.Layouts], namespace: MicaWeb]}

  alias Mica.Repo
  alias Systems.Account
  alias Systems.Alliance
  alias Systems.Assignment
  alias Systems.Crew

  def launch(%{assigns: %{current_user: user}} = conn, %{"tool_id" => tool_id}) do
    with {id, ""} <- Integer.parse(tool_id),
         %Alliance.ToolModel{alliance: %Alliance.Model{} = alliance} = tool <- tool(id),
         :ok <- open(tool, user),
         :ok <- signed_in_with(conn, alliance),
         %Crew.TaskModel{} = task <- Assignment.Public.participant_task(tool, user),
         {:ok, url} <- Alliance.Public.launch(tool, task, user, context()) do
      redirect(conn, external: url)
    else
      {:sign_in, provider} -> sign_in(conn, provider)
      _ -> Assignment.ErrorHTML.task_unavailable(conn)
    end
  end

  # As on the crew page: work starts only while the assignment is online, or for a tester
  defp open(tool, user) do
    case Assignment.Public.get_by_tool(tool, [:crew]) do
      %Assignment.Model{status: :online} ->
        :ok

      %Assignment.Model{} = assignment ->
        if Assignment.Public.tester?(assignment, user), do: :ok, else: :closed

      nil ->
        :closed
    end
  end

  # Next launches only in a session that the Alliance's own sign-in started (contract
  # §3.1): an account that merely has that provider linked, but signed in another way,
  # signs in there first.
  defp signed_in_with(conn, %Alliance.Model{identity_provider: identity_provider}) do
    case Account.Public.session_sign_in_method(get_session(conn, :user_token)) do
      ^identity_provider -> :ok
      _other -> {:sign_in, identity_provider}
    end
  end

  # The provider's sign-in brings the user back here (`UserAuth.log_in_user/4`)
  defp sign_in(%{request_path: request_path} = conn, provider) do
    conn
    |> put_session(:user_return_to, request_path)
    |> redirect(to: "/auth/" <> provider)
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
