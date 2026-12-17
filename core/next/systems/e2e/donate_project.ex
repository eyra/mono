defmodule Next.Frameworks.E2E.DonateProject do
  @moduledoc """
  The project of the E2E donate assignment: a project of the E2E researcher, as
  they would make it, with the assignment in its root next to its storage
  endpoint (the Data card). Donations go to that endpoint, and the donate spec
  opens the Data card to find the participant.

  Older fixtures had the assignment in a loose project node. `ensure!/2` moves
  it into a new project once; that node's own storage item stays behind unused.
  A project the researcher no longer owns (deleted on the Projects page) is
  replaced the same way.
  """

  alias Mica.Repo
  alias Systems.Assignment
  alias Systems.Project

  @name "E2E Donate"

  @doc "Puts `assignment` in a project `researcher` owns, unless it is; returns the project's path."
  def ensure!(%Assignment.Model{id: assignment_id}, researcher) do
    item =
      case Repo.get_by(Project.ItemModel, assignment_id: assignment_id) do
        nil -> insert_item!(assignment_id, create_project!(researcher))
        item -> keep_or_move!(item, researcher)
      end

    "/project/node/#{item.node_id}"
  end

  defp keep_or_move!(%Project.ItemModel{node_id: node_id} = item, researcher) do
    if owned_root?(node_id, researcher) do
      item
    else
      %{root_id: root_id} = create_project!(researcher)
      item |> Ecto.Changeset.change(node_id: root_id) |> Repo.update!()
    end
  end

  defp owned_root?(node_id, researcher) do
    researcher
    |> Project.Public.list_owned_projects()
    |> Enum.any?(&(&1.root_id == node_id))
  end

  defp insert_item!(assignment_id, %{root_id: root_id}) do
    Mica.Factories.insert!(:project_item, %{
      name: "e2e_assignment_item",
      project_path: [],
      node_id: root_id,
      assignment_id: assignment_id
    })
  end

  defp create_project!(researcher) do
    {:ok, %{project: project}} = Project.Assembly.create(@name, researcher, :empty)
    project
  end
end
