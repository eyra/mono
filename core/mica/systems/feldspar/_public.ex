defmodule Systems.Feldspar.Public do
  use Mica, :public
  import Ecto.Query, warn: false
  alias Mica.Repo

  require Logger

  alias Systems.{
    Assignment,
    Feldspar,
    Monitor,
    Workflow
  }

  import Feldspar.Private, only: [get_backend: 0]

  @started_window_seconds 24 * 60 * 60

  def get_tool!(id, preload \\ []) do
    from(tool in Feldspar.ToolModel, preload: ^preload)
    |> Repo.get!(id)
  end

  def prepare_tool(attrs, auth_node \\ auth_module().prepare_node()) do
    %Feldspar.ToolModel{}
    |> Feldspar.ToolModel.changeset(attrs)
    |> Ecto.Changeset.put_assoc(:auth_node, auth_node)
  end

  def store(zip_file, original_filename) do
    get_backend().store(zip_file, original_filename)
  end

  def get_public_url(id) do
    get_backend().get_public_url(id)
  end

  def remove(id) do
    get_backend().remove(id)
  end

  @doc """
  Logs the Monitor event that the user's donation for the workflow item is stored.
  The caller skips testers, as for the other performance events.
  """
  def log_donated(%Workflow.ItemModel{} = workflow_item, user_ref) do
    Monitor.Public.log({workflow_item, :donated, user_ref})
  end

  @doc "Whether a donation from the user for the workflow item was ever stored."
  def donated?(%Workflow.ItemModel{} = workflow_item, user_ref) do
    Monitor.Public.exists?(Monitor.Public.event({workflow_item, :donated, user_ref}))
  end

  @doc """
  Logs a warning when the user's Feldspar app for the workflow item ended normally while no
  donation of theirs for it was ever stored. Testers are skipped. The line names the
  assignment, the workflow item, the platform class and the number of participants who
  started the item in the last 24 hours, never the participant.
  """
  def warn_if_no_donation(assignment_id, workflow_item_id, user, platform)
      when not is_nil(assignment_id) and not is_nil(workflow_item_id) and not is_nil(user) do
    workflow_item = %Workflow.ItemModel{id: workflow_item_id}
    assignment = Assignment.Public.get(assignment_id, [:crew])

    if not Assignment.Public.tester?(assignment, user) and not donated?(workflow_item, user) do
      Logger.metadata(log_metadata(assignment_id, workflow_item_id))

      Logger.warning(
        "[Feldspar.NoDonation] Task ended without a donation, " <>
          "assignment_id=#{assignment_id} task=#{workflow_item_id} platform=#{platform} " <>
          "started_24h=#{started_since(workflow_item, @started_window_seconds)}"
      )
    end

    :ok
  end

  def warn_if_no_donation(_assignment_id, _workflow_item_id, _user, _platform), do: :ok

  # The keys the donate endpoint sets too, so an AppSignal trigger can filter on them;
  # production logs all metadata
  defp log_metadata(assignment_id, workflow_item_id) do
    [feldspar_assignment_id: to_string(assignment_id), feldspar_task: to_string(workflow_item_id)]
  end

  # Testers log no started event, so this counts participants only
  defp started_since(workflow_item, seconds) do
    since = NaiveDateTime.add(NaiveDateTime.utc_now(), -seconds)
    Monitor.Public.unique_since(Monitor.Public.event({workflow_item, :started}), since)
  end
end

defimpl Mica.Persister, for: Systems.Feldspar.ToolModel do
  def save(_tool, changeset) do
    case Frameworks.Utility.EctoHelper.update_and_dispatch(changeset, :feldspar_tool) do
      {:ok, %{feldspar_tool: feldspar_tool}} -> {:ok, feldspar_tool}
      _ -> {:error, changeset}
    end
  end
end
