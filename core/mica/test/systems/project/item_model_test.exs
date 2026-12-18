defmodule Systems.Project.ItemModelTest do
  use Mica.DataCase

  alias Frameworks.Utility.ViewModelBuilder
  alias Mica.ImageHelpers
  alias Systems.Assignment
  alias Systems.Project

  defp item_card(item) do
    item
    |> Repo.preload(Project.ItemModel.preload_graph(:down))
    |> ViewModelBuilder.view_model({Project.NodePage, :item_card}, %{
      timezone: "Europe/Amsterdam"
    })
  end

  defp assignment_card(image_id) do
    assignment = %Assignment.Model{
      id: 7,
      status: :concept,
      info: %Assignment.InfoModel{image_id: image_id, subject_count: 0}
    }

    %Project.ItemModel{id: 3, name: "Study", assignment_id: 7, assignment: assignment}
    |> ViewModelBuilder.view_model({Project.NodePage, :item_card}, %{
      timezone: "Europe/Amsterdam"
    })
  end

  test "a renamed Data item card keeps its endpoint link and has no rename or delete" do
    creator = Factories.insert!(:creator)

    {:ok, %{storage_setup: %{item: item, endpoint: %{id: endpoint_id}}}} =
      Project.Assembly.create("Project", creator, :empty)

    expected_path = "/storage/endpoint/#{endpoint_id}/content"
    item = %{item | name: "Research files"}

    assert %{
             type: :data,
             title: "Research files",
             left_actions: [],
             right_actions: [],
             path: ^expected_path
           } = item_card(item)
  end

  test "Data item card has no icon" do
    creator = Factories.insert!(:creator)
    {:ok, %{storage_setup: %{item: item}}} = Project.Assembly.create("Project", creator, :empty)

    refute Map.get(item_card(item), :icon_url)
  end

  test "Data item card without donations shows the empty illustration and No data" do
    creator = Factories.insert!(:creator)
    {:ok, %{storage_setup: %{item: item}}} = Project.Assembly.create("Project", creator, :empty)

    assert %{
             type: :data,
             label: nil,
             illustration: "data_card_no_data.svg",
             info: ["No data"]
           } = item_card(item)
  end

  test "Data item card with donations shows the illustration with data and when it was updated" do
    creator = Factories.insert!(:creator)

    {:ok, %{storage_setup: %{item: item, endpoint: endpoint}}} =
      Project.Assembly.create("Project", creator, :empty)

    Systems.Monitor.Public.log({endpoint, :files})

    assert %{
             type: :data,
             label: nil,
             illustration: "data_card_has_data.svg",
             info: ["Updated at: " <> _]
           } = item_card(item)
  end

  test "item named Data without storage keeps rename and delete" do
    item =
      Project.Factories.build_assignment()
      |> Project.Factories.build_item("Data")
      |> Project.Factories.build_node()
      |> Repo.insert!()
      |> then(fn %{items: [item]} -> item end)

    assert %{left_actions: [_rename], right_actions: [_delete]} = item_card(item)
  end

  describe "item card of an assignment" do
    test "without its own image shows the default image" do
      default_image_info = ImageHelpers.get_image_info(nil, 400, 200)

      assert %{url: _} = default_image_info
      assert %{image_info: ^default_image_info} = assignment_card(nil)
    end

    test "with its own image shows that image" do
      image_id = "raw_url=https%3A%2F%2Fexample.org%2Fbanner.jpg&username=u&name=n&blur_hash=x"
      image_info = ImageHelpers.get_image_info(image_id, 400, 200)

      assert image_info != ImageHelpers.get_image_info(nil, 400, 200)
      assert %{image_info: ^image_info} = assignment_card(image_id)
    end
  end
end
