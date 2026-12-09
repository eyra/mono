defmodule MicaSaas.Systems.Project.CardViewTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias Systems.Project

  defp card(left_actions, right_actions) do
    %{
      type: :secondary,
      id: 1,
      title: "Data",
      path: "/storage/endpoint/1/content",
      image_info: nil,
      icon_url: nil,
      label: %{type: :tertiary, text: "Storage"},
      tags: ["Storage"],
      info: ["0 files"],
      left_actions: left_actions,
      right_actions: right_actions
    }
  end

  test "a data card shows the illustration and no label" do
    data =
      %{card([], []) | type: :data, label: nil} |> Map.put(:illustration, "data_card_no_data.svg")

    html = render_component(&Project.CardView.dynamic/1, card: data)

    assert html =~ "data_card_no_data.svg"
    assert html =~ "0 files"
  end
end
