defmodule Systems.Project.CardViewTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias Systems.Project

  defp card(info) do
    %{
      type: :secondary,
      id: 7,
      title: "Leaderboard",
      label: nil,
      tags: ["Leaderboard"],
      info: info,
      left_actions: [],
      right_actions: []
    }
  end

  # The cards of a row share their height, so a body pushed to the bottom of
  # its card moves its tags up when its info line wraps, out of line with the
  # tags of the cards next to it.
  test "the tags and info follow the title instead of sitting at the bottom of the card" do
    html =
      render_component(&Project.CardView.dynamic/1,
        card: card(["0 submissions  |  2026-12-01 13:50"])
      )
      |> Floki.parse_fragment!()

    assert [_] = Floki.find(html, "#card-7-body")
    assert [] = Floki.find(html, ".mt-auto #card-7-body")
  end
end
