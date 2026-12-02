defmodule Systems.Project.CardViewTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias Systems.Project

  @image_info %{url: "https://example.org/banner.jpg", width: 400, height: 200, blur_hash: ""}

  defp render_card(image_info, info) do
    render_component(&Project.CardView.dynamic/1,
      card: %{
        type: :secondary,
        id: 7,
        title: "Leaderboard",
        label: nil,
        image_info: image_info,
        tags: ["Leaderboard"],
        info: info,
        left_actions: [],
        right_actions: []
      }
    )
    |> Floki.parse_fragment!()
  end

  defp classes(element), do: element |> Floki.attribute("class") |> Enum.join(" ")

  # The cards of a row share their height, and the top of a card with a banner
  # image is higher than one without. On subgrid rows each section of a card
  # sits on the same grid row as that section of the cards next to it, so a
  # banner image or a wrapping info line moves no other card's tags.
  defp assert_sections_on_grid_rows(html) do
    [card_item] = html
    assert classes(card_item) =~ "row-span-4 grid grid-rows-[subgrid]"
    assert html |> Floki.find("#card-7") |> classes() =~ "grid-rows-[subgrid]"

    [open] = Floki.find(html, "#card-7-open")
    assert classes(open) =~ "grid-rows-[subgrid]"

    [top, title, body] = Floki.children(open, include_text: false)
    assert Floki.attribute(top, "id") == ["card-7-top"]
    assert Floki.attribute(title, "id") == ["card-7-title"]
    assert [_] = Floki.find(body, "#card-7-body")
    refute classes(body) =~ "mt-auto"
  end

  test "a card with a banner image lays its top, title and body on the grid's rows" do
    html = render_card(@image_info, ["0 participants"])

    assert [_] = Floki.find(html, "#card-7-top .h-image-card")
    assert_sections_on_grid_rows(html)
  end

  test "a card without a banner image and with a wrapping info line lays its top, title and body on the grid's rows" do
    html = render_card(nil, ["0 submissions  |  2026-12-01 13:50"])

    assert [] = Floki.find(html, "#card-7-top .h-image-card")
    assert_sections_on_grid_rows(html)
  end
end
