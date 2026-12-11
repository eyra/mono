defmodule Systems.Alliance.LaunchController do
  @moduledoc """
  Starts a participant's task at its Alliance: signs a launch token at the moment of the
  click and redirects the browser to the Alliance's launch URL with it (contract §3).

  A session that the Alliance's own sign-in didn't start goes to that sign-in first and
  comes back here. Like the crew page, it starts work only while the assignment is online
  (or for a tester), with its consent signed and an activated account. A participant's
  task whose questionnaire ID the operator hasn't filled in gets the "task not set up"
  page, before any sign-in, so a participant and a tester in preview see that it isn't
  configured. A task that already ended, or a user who isn't ready for work or isn't a
  participant of the task's assignment, gets the "task unavailable" page: someone who
  wasn't invited learns nothing about the task.
  """
  use MicaWeb,
      {:controller, [formats: [:html], layouts: [html: MicaWeb.Layouts], namespace: MicaWeb]}

  require Logger

  alias Mica.Repo
  alias Systems.Account
  alias Systems.Alliance
  alias Systems.Assignment
  alias Systems.Crew

  def launch(%{assigns: %{current_user: user}} = conn, %{"tool_id" => tool_id}) do
    with {id, ""} <- Integer.parse(tool_id),
         %Alliance.ToolModel{alliance: %Alliance.Model{} = alliance} = tool <- tool(id),
         :ok <- open(tool, user),
         %Crew.TaskModel{} = task <- Assignment.Public.participant_task(tool, user),
         :ok <- configured(tool),
         :ok <- signed_in_with(conn, alliance),
         {:ok, url} <- Alliance.Public.launch(tool, task, user, context()) do
      redirect(conn, external: url)
    else
      {:sign_in, provider} -> sign_in(conn, provider)
      {:error, :not_configured} -> Assignment.ErrorHTML.task_not_configured(conn)
      {:error, :no_signing_key} -> no_signing_key!()
      _ -> Assignment.ErrorHTML.task_unavailable(conn)
    end
  end

  # A deployment without a signing key can't launch anyone: an error for the operator (log
  # and AppSignal), not a participant state
  @spec no_signing_key!() :: no_return()
  defp no_signing_key! do
    Logger.error("[Alliance] can't launch: " <> Alliance.NoSigningKeyError.message())
    raise Alliance.NoSigningKeyError
  end

  defp configured(tool) do
    if Alliance.ToolModel.configured?(tool), do: :ok, else: {:error, :not_configured}
  end

  # By the crew page's rules: online (or a tester), consent signed, account activated
  defp open(tool, user) do
    case Assignment.Public.get_by_tool(tool, [:crew, :consent_agreement]) do
      %Assignment.Model{} = assignment ->
        if Assignment.Public.ready_for_work?(assignment, user), do: :ok, else: :closed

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

defmodule Systems.Alliance.NoSigningKeyError do
  @message "SIGNING_KEY is not set, so Next can't sign the launch token an Alliance needs " <>
             "(Systems.Account.Auth.SigningKey); set it on this deployment"

  defexception message: @message, plug_status: 503

  def message, do: @message
end
