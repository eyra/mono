defmodule Systems.Project.ItemModelTest do
  use ExUnit.Case, async: true

  alias Frameworks.Utility.ViewModelBuilder
  alias Mica.ImageHelpers
  alias Systems.Assignment
  alias Systems.Project

  defp item_card(image_id) do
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

  describe "item card of an assignment" do
    test "without its own image shows the default image" do
      default_image_info = ImageHelpers.get_image_info(nil, 400, 200)

      assert %{url: _} = default_image_info
      assert %{image_info: ^default_image_info} = item_card(nil)
    end

    test "with its own image shows that image" do
      image_id = "raw_url=https%3A%2F%2Fexample.org%2Fbanner.jpg&username=u&name=n&blur_hash=x"
      image_info = ImageHelpers.get_image_info(image_id, 400, 200)

      assert image_info != ImageHelpers.get_image_info(nil, 400, 200)
      assert %{image_info: ^image_info} = item_card(image_id)
    end
  end
end
