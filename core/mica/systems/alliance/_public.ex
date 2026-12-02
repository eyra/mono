defmodule Systems.Alliance.Public do
  @moduledoc """

  Alliance tools allow a researcher to setup a link to an external web
  tool. The participant goes through the flow described below:

  - Receive invitation to start a alliance (mail, push etc.).
  - Open alliance tool, this opens it on the platform and requires authentication.
  - The participant is then redirected to the alliance at a 3rd party web-application.
  - After completion the user is redirect back to the platform.
  - The platform registers the completion of this alliance for the participant.


  A researcher is required to configure the 3rd party application with a redirect
  link. The redirect link to be used is show on the alliance tool configuration
  screen (with copy button).

  IDEA: The tool requires a sucessful round-trip with a verify flow to ensure
  that everything is configured correctly.

  Participants need to be invited to a particular alliance explicitly. This avoids
  the situation where a new user joins a study and then can immediately complete
  previous alliances.

  Once a participant has completed a alliance they are no longer allowed to enter it
  a second time. The status is clearly shown when the attempt to do so.

  IDEA: A list of alliances can be access by the notification icon which is shown
  on all screens.
  """
  use Mica, :public
  import Ecto.Query, warn: false
  alias Ecto.Multi
  alias Mica.Repo

  alias Frameworks.{
    Signal
  }

  alias Systems.{
    Alliance
  }

  alias Systems.Account
  alias Systems.Crew

  @doc """
  Returns the list of alliance_tools.
  """
  def list_tools do
    Repo.all(Alliance.ToolModel)
  end

  @doc """
  Gets a single alliance_tool.

  Raises `Ecto.NoResultsError` if the Alliance tool does not exist.
  """
  def get_tool!(id), do: Repo.get!(Alliance.ToolModel, id)
  def get_tool(id), do: Repo.get(Alliance.ToolModel, id)

  @doc """
  Creates a alliance_tool.
  """
  def prepare_tool(attrs, auth_node \\ auth_module().prepare_node()) do
    %Alliance.ToolModel{}
    |> Alliance.ToolModel.changeset(:mount, attrs)
    |> Ecto.Changeset.put_assoc(:auth_node, auth_node)
  end

  @doc """
  Updates a alliance_tool.
  """
  def update_tool(%Alliance.ToolModel{} = alliance_tool, type, attrs) do
    alliance_tool
    |> Alliance.ToolModel.changeset(type, attrs)
    |> update_tool()
  end

  def update_tool(_, _, _), do: {:error, nil}

  def update_tool(changeset) do
    result =
      Multi.new()
      |> Repo.multi_update(:tool, changeset)
      |> Repo.commit()

    with {:ok, %{tool: tool}} <- result do
      Signal.Public.dispatch!({:alliance_tool, :updated}, %{alliance_tool: tool})
    end

    result
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking alliance_tool changes.
  """
  def change_tool(
        %Alliance.ToolModel{} = alliance_tool,
        type,
        attrs \\ %{}
      ) do
    Alliance.ToolModel.changeset(alliance_tool, type, attrs)
  end

  def copy(%Alliance.ToolModel{} = tool, auth_node) do
    %Alliance.ToolModel{}
    |> Alliance.ToolModel.changeset(:copy, Map.from_struct(tool))
    |> Ecto.Changeset.put_assoc(:auth_node, auth_node)
    |> Repo.insert!()
  end

  def ready?(%Alliance.ToolModel{} = alliance_tool), do: Alliance.ToolModel.ready?(alliance_tool)

  @launch_typ "questionnaire-launch+jwt"
  @launch_seconds 60

  @doc """
  The URL that starts `task` at the tool's Alliance for `user`: the Alliance's launch URL
  with a launch token Next signed (contract §3.2). `context` carries Next's `issuer` and
  the `return_url` the Alliance sends the participant back to.

  Refuses a task that already ended, and a user who didn't sign in with the Alliance's
  own sign-in, since the token's `sub` is the one that sign-in issued.
  """
  def launch(
        %Alliance.ToolModel{
          alliance: %Alliance.Model{} = alliance,
          questionnaire_id: questionnaire_id
        },
        %Crew.TaskModel{status: :pending} = task,
        %Account.User{} = user,
        %{issuer: issuer, return_url: return_url}
      )
      when is_binary(questionnaire_id) do
    with {:ok, sub} <- sub(user, alliance),
         {:ok, launch} <- insert_launch(alliance, task, sub, questionnaire_id),
         {:ok, token} <- sign_launch(launch, alliance, issuer, return_url) do
      {:ok, launch_url(alliance, token)}
    end
  end

  def launch(
        %Alliance.ToolModel{alliance: %Alliance.Model{}},
        %Crew.TaskModel{},
        _user,
        _context
      ),
      do: {:error, :task_ended}

  defp sub(%Account.User{id: user_id}, %Alliance.Model{identity_provider: identity_provider}) do
    with {:ok, satellite} <- satellite(identity_provider),
         %{sub: sub} when is_binary(sub) <- Repo.get_by(satellite, user_id: user_id) do
      {:ok, sub}
    else
      _ -> {:error, :not_signed_in_with_identity_provider}
    end
  end

  defp satellite(identity_provider) do
    case Enum.find(Account.Auth.Methods.satellites(), fn {method, _module} ->
           Atom.to_string(method) == identity_provider
         end) do
      {_method, module} -> {:ok, module}
      nil -> :error
    end
  end

  defp insert_launch(
         %Alliance.Model{} = alliance,
         %Crew.TaskModel{} = task,
         sub,
         questionnaire_id
       ) do
    %Alliance.LaunchModel{}
    |> Alliance.LaunchModel.changeset(%{
      jti: Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false),
      sub: sub,
      questionnaire_id: questionnaire_id,
      expires_at: DateTime.add(DateTime.utc_now(:second), @launch_seconds)
    })
    |> Ecto.Changeset.put_assoc(:alliance, alliance)
    |> Ecto.Changeset.put_assoc(:task, task)
    |> Repo.insert()
  end

  defp sign_launch(
         %Alliance.LaunchModel{
           jti: jti,
           sub: sub,
           questionnaire_id: questionnaire_id,
           expires_at: expires_at
         },
         %Alliance.Model{audience: audience},
         issuer,
         return_url
       ) do
    Account.Auth.SigningKey.sign(
      %{
        "iss" => issuer,
        "aud" => audience,
        "sub" => sub,
        "questionnaire_id" => questionnaire_id,
        "return_url" => return_url,
        "jti" => jti,
        "iat" => DateTime.to_unix(expires_at) - @launch_seconds,
        "exp" => DateTime.to_unix(expires_at)
      },
      typ: @launch_typ
    )
  end

  defp launch_url(%Alliance.Model{launch_url: launch_url}, token) do
    uri = URI.parse(launch_url)
    query = URI.decode_query(uri.query || "") |> Map.put("launch_token", token)
    URI.to_string(%URI{uri | query: URI.encode_query(query)})
  end

  @doc """
  Records a result token an Alliance sent, by return or by webhook, and applies it to the
  task (contract §4.5): `completed` and `unavailable` are final and the first one ends the
  task; `incomplete` leaves it open. A result Next already has for that launch and status
  is acknowledged as it is; a reused `jti` is refused.
  """
  def record_result(token, issuer) when is_binary(token) and is_binary(issuer) do
    with {:ok, result} <- Alliance.ResultToken.verify(token, issuer) do
      record(result)
    end
  end

  defp record(%{launch: %Alliance.LaunchModel{id: launch_id} = launch, status: status} = result) do
    cond do
      Repo.get_by(Alliance.ResultModel, launch_id: launch_id, status: status) ->
        {:ok, %{launch: launch, status: status, task: task(launch)}}

      Repo.get_by(Alliance.ResultModel, jti: result.jti) ->
        {:error, :replayed}

      true ->
        insert_and_apply(result)
    end
  end

  defp insert_and_apply(%{
         launch: launch,
         status: status,
         reason: reason,
         jti: jti,
         expires_at: expires_at
       }) do
    %Alliance.ResultModel{}
    |> Alliance.ResultModel.changeset(%{
      status: status,
      reason: reason,
      jti: jti,
      expires_at: expires_at
    })
    |> Ecto.Changeset.put_assoc(:launch, launch)
    |> Repo.insert()
    |> case do
      {:ok, _result} ->
        {:ok, %{launch: launch, status: status, task: apply_status(task(launch), status)}}

      {:error, %Ecto.Changeset{}} ->
        record(%{launch: launch, status: status, jti: jti})
    end
  end

  defp task(%Alliance.LaunchModel{task_id: task_id}), do: Repo.get!(Crew.TaskModel, task_id)

  defp apply_status(%Crew.TaskModel{status: :pending} = task, :completed),
    do: Crew.Public.complete_task!(task)

  defp apply_status(%Crew.TaskModel{status: :pending} = task, :unavailable) do
    {:ok, %{crew_task: task}} = Crew.Public.make_task_unavailable(task)
    task
  end

  defp apply_status(%Crew.TaskModel{} = task, _status), do: task
end

defimpl Mica.Persister, for: Systems.Alliance.ToolModel do
  def save(_tool, changeset) do
    case Frameworks.Utility.EctoHelper.update_and_dispatch(changeset, :alliance_tool) do
      {:ok, %{alliance_tool: alliance_tool}} -> {:ok, alliance_tool}
      _ -> {:error, changeset}
    end
  end
end
