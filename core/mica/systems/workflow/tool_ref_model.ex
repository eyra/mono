defmodule Systems.Workflow.ToolRefModel do
  use Ecto.Schema
  use Frameworks.Utility.Schema

  require Logger

  import Ecto.Changeset
  use Gettext, backend: MicaWeb.Gettext

  alias Frameworks.Concept

  alias Systems.Workflow
  alias Systems.Document
  alias Systems.Alliance
  alias Systems.Lab
  alias Systems.Manual
  alias Systems.Feldspar
  alias Next.Systems.Graphite
  alias Systems.Instruction
  alias Next.Systems.Zircon

  schema "tool_refs" do
    field(:special, Ecto.Atom)
    # code-registry: the registered `Mica.Tool` type and the tool's id, kept equal to
    # the per-type column below by the `registry_sync` trigger. Read back after every
    # write, because the trigger, not the changeset, sets them while the per-type
    # columns are still written.
    field(:tool_type, Mica.Tool.Type, read_after_writes: true)
    field(:tool_id, :id, read_after_writes: true)
    # The tool itself, loaded per type through the registry (`Mica.Tools.preload/2`,
    # which `Mica.Repo.preload/3` runs for a `tool:` entry in a preload graph).
    # `:not_loaded` until then; `nil` for `none`, a retired or unknown type, or a
    # missing tool row.
    field(:tool, :any, virtual: true, default: :not_loaded)

    belongs_to(:alliance_tool, Alliance.ToolModel)
    belongs_to(:manual_tool, Manual.ToolModel)
    belongs_to(:document_tool, Document.ToolModel)
    belongs_to(:feldspar_tool, Feldspar.ToolModel)
    belongs_to(:graphite_tool, Graphite.ToolModel)
    belongs_to(:instruction_tool, Instruction.ToolModel)
    belongs_to(:lab_tool, Lab.ToolModel)
    belongs_to(:zircon_screening_tool, Zircon.Screening.ToolModel)

    has_one(:workflow_item, Workflow.ItemModel, foreign_key: :tool_ref_id)

    timestamps()
  end

  @required_fields ~w(special)a
  @fields @required_fields

  @doc false
  def changeset(tool_ref, attrs) do
    tool_ref
    |> cast(attrs, @fields)
    |> validate_required(@required_fields)
  end

  # The tool and its own graph (`Mica.Tools.preload/2`). Only `Mica.Repo.preload/3`
  # understands the `tool:` entry: a query `preload:` with it raises.
  def preload_graph(:down), do: [tool: :down]

  # Task lists only need the tool record to choose and launch its view.
  # Loading each tool's full graph makes that context part of the LiveView session.
  # A tool view that shows the tool's nested data loads it itself.
  def preload_graph(:tool), do: [tool: :record]

  def auth_tree(%Workflow.ToolRefModel{} = tool_ref) do
    Concept.ToolModel.auth_tree(tool(tool_ref))
  end

  def flatten(tool_ref), do: tool(tool_ref)

  def form(%{special: special} = tool_ref), do: Concept.ToolModel.form(tool(tool_ref), special)

  def external_path(%{tool: %Alliance.ToolModel{} = alliance_tool}, next_id) do
    Alliance.ToolModel.external_path(alliance_tool, next_id)
  end

  def external_path(_, _), do: nil

  def tool_field(tool), do: String.to_existing_atom("#{Concept.ToolModel.key(tool)}_tool")

  @doc """
  The ref's tool, as `Mica.Tools.preload/2` loaded it: `nil` for `none`, a retired
  or unknown type, or a missing tool row. A tool that was never loaded is a missed
  preload: tests raise on it (`config :mica, raise_on_unloaded_tool: true`), and
  elsewhere it is logged and read as `nil`.
  """
  def tool(%{tool: :not_loaded} = tool_ref), do: not_loaded(tool_ref)
  def tool(%{tool: tool}), do: tool

  defp not_loaded(tool_ref) do
    message =
      "the tool of tool ref #{inspect(tool_ref.id)} (#{inspect(tool_ref.tool_type)}) was not " <>
        "loaded: preload it with ToolRefModel.preload_graph/1 through Mica.Repo.preload/3"

    if Mica.Env.get(:raise_on_unloaded_tool, false), do: raise(ArgumentError, message)

    Logger.error(message)
    nil
  end

  def tag(%Workflow.ToolRefModel{special: :questionnaire}),
    do: dgettext("eyra-project", "tool_ref.tag.questionnaire")

  def tag(%Workflow.ToolRefModel{special: :graphite}),
    do: dgettext("eyra-project", "tool_ref.tag.graphite")

  def tag(%Workflow.ToolRefModel{special: _special}) do
    dgettext("eyra-project", "tool_ref.tag.default")
  end
end
