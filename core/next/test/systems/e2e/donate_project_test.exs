defmodule Next.Systems.E2E.DonateProjectTest do
  use Mica.DataCase, async: true

  alias Mica.Factories
  alias Next.Frameworks.E2E.DonateProject
  alias Systems.Assignment
  alias Systems.Project
  alias Systems.Storage

  setup do
    researcher = Factories.insert!(:creator)
    assignment = Assignment.Factories.create_assignment(31, 1, :online)
    %{researcher: researcher, assignment: assignment}
  end

  # As the E2E setup made it before: a loose project node with the assignment
  # and its own storage endpoint.
  defp put_in_loose_node(assignment) do
    node = Factories.insert!(:project_node, %{name: "e2e_test_node", project_path: []})

    endpoint =
      Storage.Public.prepare_endpoint(:builtin, %{key: "e2e_test_storage_#{assignment.id}"})
      |> Repo.insert!()

    Factories.insert!(:project_item, %{
      name: "item",
      project_path: [],
      node_id: node.id,
      assignment_id: assignment.id
    })

    Factories.insert!(:project_item, %{
      name: "data",
      project_path: [],
      node_id: node.id,
      storage_endpoint_id: endpoint.id
    })

    endpoint
  end

  defp root_path(researcher) do
    [%{root_id: root_id}] = Project.Public.list_owned_projects(researcher)
    "/project/node/#{root_id}"
  end

  test "moves an older fixture into a project of the researcher once, where donations go to its Data card",
       %{researcher: researcher, assignment: assignment} do
    old_endpoint = put_in_loose_node(assignment)

    path = DonateProject.ensure!(assignment, researcher)

    assert path == root_path(researcher)
    assert DonateProject.ensure!(assignment, researcher) == path
    assert [_one] = Project.Public.list_owned_projects(researcher)

    assert {:ok, %Storage.EndpointModel{} = endpoint} =
             Project.Public.get_storage_endpoint_by(assignment)

    refute endpoint.id == old_endpoint.id
  end

  test "puts a new fixture in a project of the researcher", %{
    researcher: researcher,
    assignment: assignment
  } do
    assert DonateProject.ensure!(assignment, researcher) == root_path(researcher)
    assert {:ok, %Storage.EndpointModel{}} = Project.Public.get_storage_endpoint_by(assignment)
  end

  test "moves the fixture into a new project when the researcher deleted theirs", %{
    researcher: researcher,
    assignment: assignment
  } do
    path = DonateProject.ensure!(assignment, researcher)

    [project] = Project.Public.list_owned_projects(researcher, preload: [:auth_node])
    Project.Assembly.delete(project)

    new_path = DonateProject.ensure!(assignment, researcher)

    refute new_path == path
    assert new_path == root_path(researcher)
  end
end
