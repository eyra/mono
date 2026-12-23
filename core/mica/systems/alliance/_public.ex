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
  use Gettext, backend: MicaWeb.Gettext
  import Ecto.Query, warn: false
  alias Ecto.Multi
  alias Mica.Repo

  alias Frameworks.Builder.LibraryItemModel
  alias Frameworks.Builder.LibraryModel

  alias Frameworks.{
    Signal
  }

  alias Systems.{
    Alliance
  }

  alias Systems.Account
  alias Systems.Assignment
  alias Systems.Crew
  alias Systems.Workflow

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

  @doc """
  `workflow_config` with a questionnaire block for each Alliance of an organisation `user`
  is a member of, right after the template's own questionnaire block (contract, Setup). A
  template without a questionnaire block, or a page without a signed-in user, gets none.
  Members only, as for the panel import (`Systems.Assignment.PanelImport.may_import?/3`):
  an owner who isn't a member couldn't enroll anyone on such a task.

  The block sets the task's Alliance, which nothing else can change: the task launches
  only at that Alliance's registered launch URL, and its operator fills in only the
  questionnaire ID.
  """
  def add_library_items(
        %Workflow.Config{library: %LibraryModel{items: items} = library} = workflow_config,
        %Account.User{} = user
      ) do
    case Enum.split_while(items, &(LibraryItemModel.special(&1) != :questionnaire)) do
      {_items, []} ->
        workflow_config

      {before, [questionnaire | rest]} ->
        alliance_items = user |> list_alliances() |> Enum.map(&library_item/1)
        items = before ++ [questionnaire | alliance_items] ++ rest
        %{workflow_config | library: %{library | items: items}}
    end
  end

  def add_library_items(%Workflow.Config{} = workflow_config, nil), do: workflow_config

  defp list_alliances(user) do
    org_auth_node_ids = auth_module().query_node_ids(role: :member, principal: user)

    from(alliance in Alliance.Model,
      join: org in assoc(alliance, :org),
      where: org.auth_node_id in subquery(org_auth_node_ids) and is_nil(org.archived_at),
      order_by: [alliance.name, alliance.id]
    )
    |> Repo.all()
  end

  # The block is the researcher's choice of task type: its title and text come from
  # here and never from the Alliance's name, which is internal only (Melle, 23 Dec 2026).
  defp library_item(%Alliance.Model{id: id} = alliance) do
    {title, description} = library_texts(alliance)

    %LibraryItemModel{
      id: "alliance_questionnaire_#{id}",
      special: :questionnaire,
      type: :alliance_tool,
      tool_attrs: %{alliance_id: id},
      title: title,
      description: description
    }
  end

  # English only for now: creators see English.
  defp library_texts(alliance) do
    if test_host?(alliance) do
      {dgettext("eyra-alliance", "library.item.test.title"),
       dgettext("eyra-alliance", "library.item.test.description")}
    else
      {dgettext("eyra-alliance", "library.item.integrated.title"),
       dgettext("eyra-alliance", "library.item.integrated.description")}
    end
  end

  @test_host "eyra-reference.fly.dev"

  @doc """
  Whether the Alliance is Eyra's test survey host (github.com/eyra/reference): it
  launches over https at #{@test_host}, an address only Eyra registers.
  """
  def test_host?(%Alliance.Model{launch_url: launch_url}) when is_binary(launch_url) do
    case URI.new(launch_url) do
      {:ok, %URI{scheme: "https", host: host}} when is_binary(host) ->
        String.downcase(host) == @test_host

      _ ->
        false
    end
  end

  def test_host?(_alliance), do: false

  @launch_typ "questionnaire-launch+jwt"
  @launch_seconds 60

  @doc """
  The URL that starts `task` at the tool's Alliance for `user`: the Alliance's launch URL
  with a launch token Next signed (contract §3.2). `context` carries Next's `issuer` and
  the `return_url` the Alliance sends the participant back to.

  Refuses a task whose questionnaire ID the operator hasn't filled in
  (`{:error, :not_configured}`), a task that already ended, and a user who didn't sign in
  with the Alliance's own sign-in, since the token's `sub` is the one that sign-in issued.
  """
  def launch(%Alliance.ToolModel{alliance: %Alliance.Model{}} = tool, task, user, context) do
    if Alliance.ToolModel.configured?(tool),
      do: launch_configured(tool, task, user, context),
      else: {:error, :not_configured}
  end

  defp launch_configured(
         %Alliance.ToolModel{alliance: alliance, questionnaire_id: questionnaire_id},
         %Crew.TaskModel{status: :pending} = task,
         %Account.User{} = user,
         %{issuer: issuer, return_url: return_url}
       ) do
    with {:ok, sub} <- sub(user.id, alliance),
         {:ok, token} <-
           record_and_sign(alliance, task, user, sub, questionnaire_id, issuer, return_url) do
      {:ok, launch_url(alliance, token)}
    end
  end

  defp launch_configured(_tool, %Crew.TaskModel{}, _user, _context), do: {:error, :task_ended}

  @doc """
  The `sub` the Alliance's own sign-in gives the user, from its satellite: the only place
  Next keeps it. A launch token names it, and a result must name it again
  (`Alliance.ResultToken`). `{:error, :not_signed_in_with_identity_provider}` for a user
  without one, such as one whose satellite was deleted with their account.
  """
  def sub(user_id, %Alliance.Model{identity_provider: identity_provider})
      when is_integer(user_id) do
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

  # One transaction, with the task locked as `record/1` locks it: a task that a result
  # ended meanwhile gets no launch, and a launch is kept, and the task marked started, only
  # when it was signed. Repo.commit/2 runs the after-commit work of the started event.
  defp record_and_sign(alliance, task, user, sub, questionnaire_id, issuer, return_url) do
    Multi.new()
    |> Multi.run(:task, fn _repo, _changes -> pending_task(task) end)
    |> Multi.run(:launch, fn _repo, %{task: task} ->
      insert_launch(alliance, task, user, questionnaire_id)
    end)
    |> Multi.run(:token, fn _repo, %{launch: launch} ->
      sign_launch(launch, sub, alliance, issuer, return_url)
    end)
    |> Multi.run(:started, fn _repo, %{task: task} -> Crew.Public.start_task(task) end)
    |> Repo.commit()
    |> case do
      {:ok, %{token: token}} -> {:ok, token}
      {:error, _step, reason, _changes} -> {:error, reason}
    end
  end

  defp pending_task(%Crew.TaskModel{id: task_id}) do
    case lock_task(task_id) do
      %Crew.TaskModel{status: :pending} = task -> {:ok, task}
      %Crew.TaskModel{} -> {:error, :task_ended}
    end
  end

  defp insert_launch(
         %Alliance.Model{} = alliance,
         %Crew.TaskModel{} = task,
         %Account.User{} = user,
         questionnaire_id
       ) do
    %Alliance.LaunchModel{}
    |> Alliance.LaunchModel.changeset(%{
      jti: Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false),
      questionnaire_id: questionnaire_id,
      expires_at: DateTime.add(DateTime.utc_now(:second), @launch_seconds)
    })
    |> Ecto.Changeset.put_assoc(:alliance, alliance)
    |> Ecto.Changeset.put_assoc(:task, task)
    |> Ecto.Changeset.put_assoc(:user, user)
    |> Repo.insert()
  end

  defp sign_launch(
         %Alliance.LaunchModel{
           jti: jti,
           questionnaire_id: questionnaire_id,
           expires_at: expires_at
         },
         sub,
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

  # The registered URL as it is, with the token appended to its query
  defp launch_url(%Alliance.Model{launch_url: launch_url}, token) do
    parameter = "launch_token=" <> URI.encode_www_form(token)

    case URI.parse(launch_url) do
      %URI{query: query} = uri when query in [nil, ""] ->
        URI.to_string(%URI{uri | query: parameter})

      %URI{query: query} = uri ->
        URI.to_string(%URI{uri | query: query <> "&" <> parameter})
    end
  end

  @doc """
  Whether `task` is a task at an Alliance: one that only a result the Alliance signed may
  complete (`Crew.Public.complete_task/1` asks).
  """
  def signed_result_required?(%Crew.TaskModel{} = task) do
    with item_id when is_binary(item_id) <- Assignment.Private.workflow_item_id(task),
         {item_id, ""} <- Integer.parse(item_id) do
      at_alliance?(item_id)
    else
      _ -> false
    end
  end

  defp at_alliance?(item_id) do
    from(item in Workflow.ItemModel,
      join: tool_ref in Workflow.ToolRefModel,
      on: tool_ref.id == item.tool_ref_id,
      join: tool in Alliance.ToolModel,
      on: tool.id == tool_ref.alliance_tool_id,
      where: item.id == ^item_id and not is_nil(tool.alliance_id)
    )
    |> Repo.exists?()
  end

  @doc """
  Records a result token an Alliance sent, by return or by webhook, and applies it to the
  task (contract §4.5): `completed` and `unavailable` are final and the first one ends the
  task; `incomplete` leaves it open. A result Next already has for that launch and status
  is acknowledged as it is; a `jti` the Alliance used before is refused.

  An `unavailable` result that ends the task is reported to AppSignal as an error
  (`Alliance.UnavailableResultError`), with Next's own ids only: the Alliance's, the
  assignment's and the crew task's.
  """
  def record_result(token, issuer) when is_binary(token) and is_binary(issuer) do
    with {:ok, result} <- Alliance.ResultToken.verify(token, issuer) do
      record(result)
    end
  end

  # One transaction, with the task locked: the result and its effect on the task are
  # recorded together, and two results for one task are applied one after the other.
  # Repo.commit/2 runs the after-commit work of the task's completion, such as the
  # Monitor's telemetry, once the result is committed.
  defp record(
         %{launch: %Alliance.LaunchModel{task_id: task_id} = launch, status: status} = result
       ) do
    Multi.new()
    |> Multi.run(:task, fn _repo, _changes -> {:ok, lock_task(task_id)} end)
    |> Multi.run(:result, fn _repo, _changes -> new_result(result) end)
    |> Multi.run(:applied, fn _repo, %{task: task} -> apply_status(task, status) end)
    |> Repo.commit()
    |> case do
      {:ok, %{task: task_before, applied: task}} ->
        report_unavailable(task_before, task, launch)
        {:ok, %{launch: launch, status: status, task: task}}

      {:error, _step, reason, _changes} ->
        {:error, reason}
    end
  end

  # Once per task: only the result that ends a pending task
  defp report_unavailable(
         %Crew.TaskModel{status: :pending},
         %Crew.TaskModel{status: :unavailable, id: task_id, crew_id: crew_id},
         %Alliance.LaunchModel{alliance_id: alliance_id}
       ) do
    tags = %{
      alliance_id: alliance_id,
      assignment_id: assignment_id(crew_id),
      crew_task_id: task_id
    }

    Appsignal.send_error(
      %Alliance.UnavailableResultError{},
      [],
      &Appsignal.Span.set_sample_data(&1, "tags", tags)
    )

    :ok
  end

  defp report_unavailable(_task_before, _task, _launch), do: :ok

  defp assignment_id(crew_id) do
    case Assignment.Public.get_by(:crew_id, crew_id, []) do
      %Assignment.Model{id: id} -> id
      nil -> nil
    end
  end

  defp lock_task(task_id),
    do: Repo.one!(from(task in Crew.TaskModel, where: task.id == ^task_id, lock: "FOR UPDATE"))

  # A result Next already has for this launch and status is applied as it is (applying
  # it again changes nothing); another result of the same Alliance reusing a `jti` is refused.
  defp new_result(
         %{
           launch: %Alliance.LaunchModel{id: launch_id, alliance_id: alliance_id},
           status: status,
           jti: jti
         } = result
       ) do
    cond do
      Repo.get_by(Alliance.ResultModel, launch_id: launch_id, status: status) -> {:ok, :known}
      Repo.get_by(Alliance.ResultModel, alliance_id: alliance_id, jti: jti) -> {:error, :replayed}
      true -> insert_result(result)
    end
  end

  defp insert_result(%{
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
    |> Ecto.Changeset.put_change(:alliance_id, launch.alliance_id)
    |> Repo.insert()
    |> case do
      {:ok, result} -> {:ok, result}
      {:error, %Ecto.Changeset{}} -> {:error, :invalid_result}
    end
  end

  # `completed` and `unavailable` end a pending task; nothing changes a task that ended
  defp apply_status(%Crew.TaskModel{status: :pending} = task, :completed) do
    case Crew.Public.complete_task(task, :signed_result) do
      {:ok, %{crew_task: task}} -> {:ok, task}
      _error -> {:error, :task_not_updated}
    end
  end

  defp apply_status(%Crew.TaskModel{status: :pending} = task, :unavailable) do
    case Crew.Public.make_task_unavailable(task) do
      {:ok, %{crew_task: task}} -> {:ok, task}
      _error -> {:error, :task_not_updated}
    end
  end

  defp apply_status(%Crew.TaskModel{} = task, _status), do: {:ok, task}
end

defimpl Mica.Persister, for: Systems.Alliance.ToolModel do
  def save(_tool, changeset) do
    case Frameworks.Utility.EctoHelper.update_and_dispatch(changeset, :alliance_tool) do
      {:ok, %{alliance_tool: alliance_tool}} -> {:ok, alliance_tool}
      _ -> {:error, changeset}
    end
  end
end
