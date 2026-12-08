defmodule Next.Systems.Announcement.CardsTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias Next.Systems.Announcement

  defp item(id, unread?) do
    %{
      id: id,
      title: "Announcement #{id}",
      summary: "What changed",
      published: "2 December 2026",
      unread?: unread?,
      path: "/announcement/#{id}"
    }
  end

  defp render_cards do
    render_component(&Announcement.Cards.list/1, items: [item(1, true), item(2, false)])
    |> Floki.parse_fragment!()
  end

  defp card(html, id), do: Floki.find(html, "#announcement_item_#{id}")

  defp label(html, id),
    do: Floki.find(html, "#announcement_item_#{id} [data-testid=announcement-unread]")

  defp classes(element), do: element |> Floki.attribute("class") |> Enum.join(" ")

  defp class_list(element), do: element |> classes() |> String.split()

  defp find(html, id, testid),
    do: Floki.find(html, "#announcement_item_#{id} [data-testid=#{testid}]")

  defp tag_names({tag, _attributes, children}),
    do: {tag, children |> Enum.filter(&is_tuple/1) |> Enum.map(&tag_names/1)}

  # The summary and the date sit under the label, so a read card keeps the
  # label's room: they stay on the same lines as on an unread card.
  test "a read card has the same layout as an unread card" do
    html = render_cards()

    [unread] = card(html, 1)
    [read] = card(html, 2)

    assert tag_names(unread) == tag_names(read)
  end

  test "an unread card shows its label" do
    [label] = label(render_cards(), 1)

    assert Floki.text(label) =~ "Unread"
    refute classes(label) =~ "invisible"
    assert Floki.attribute(label, "aria-hidden") == []
  end

  test "a read card keeps the room of the label without showing it" do
    [label] = label(render_cards(), 2)

    assert classes(label) =~ "invisible"
    assert Floki.attribute(label, "aria-hidden") == ["true"]
    refute Floki.text(label) =~ "Unread"
  end

  # The cards in a row are as tall as the tallest one. A full-height card with
  # its body at the bottom keeps label, summary and date on the same lines
  # across the row, whatever the number of title lines.
  test "a card's body sits at the bottom of a full-height card" do
    html = render_cards()
    [card] = find(html, 1, "announcement-card")
    [body] = find(html, 1, "announcement-body")

    for class <- ~w(flex flex-col h-full), do: assert(class in class_list(card))
    assert "mt-auto" in class_list(body)
  end

  # The summary always takes three lines and is cut off beyond them, so the
  # date doesn't move up with a shorter summary or down with a longer one.
  test "a summary has the room of three lines and is cut off beyond them" do
    [summary] = find(render_cards(), 1, "announcement-summary")

    assert "line-clamp-3" in class_list(summary)
    assert "min-h-[3lh]" in class_list(summary)
    assert Floki.text(summary) =~ "What changed"
  end
end
