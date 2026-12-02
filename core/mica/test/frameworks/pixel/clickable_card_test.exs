defmodule Frameworks.Pixel.ClickableCardTest do
  use ExUnit.Case, async: true

  import Phoenix.Component
  import Phoenix.LiveViewTest
  import Frameworks.Pixel.ClickableCard

  defp card(assigns) do
    ~H"""
    <.clickable_card id={7} left_actions={@left_actions}>
      <:top :if={@top?}>Concept</:top>
      <:title :if={@title?}>Project title</:title>
      Body
    </.clickable_card>
    """
  end

  defp render_card(assigns) do
    %{__changed__: nil, top?: false}
    |> Map.merge(assigns)
    |> card()
    |> rendered_to_string()
    |> Floki.parse_fragment!()
  end

  defp open(html), do: html |> Floki.find("[data-testid='card_7']") |> hd()

  defp attribute(element, name) do
    case Floki.attribute(element, name) do
      [value] -> value
      [] -> nil
    end
  end

  test "the card is a focusable button" do
    card = render_card(%{title?: true, left_actions: []}) |> open()

    assert attribute(card, "role") == "button"
    assert attribute(card, "tabindex") == "0"
    assert attribute(card, "phx-hook") == "KeyboardClick"
    assert attribute(card, "id") == "card-7-open"
  end

  test "the card is named by its title" do
    html = render_card(%{title?: true, left_actions: []})

    assert html |> open() |> attribute("aria-labelledby") == "card-7-title"
    assert html |> Floki.find("#card-7-title") |> Floki.text() =~ "Project title"
  end

  test "a card without a title is named by its content, not described" do
    card = render_card(%{title?: false, top?: true, left_actions: []}) |> open()

    assert attribute(card, "aria-labelledby") == nil
    assert attribute(card, "aria-label") == nil
    assert attribute(card, "aria-describedby") == nil
  end

  test "a titled card is described by its top and its body" do
    html = render_card(%{title?: true, top?: true, left_actions: []})

    assert html |> open() |> attribute("aria-describedby") == "card-7-top card-7-body"
    assert html |> Floki.find("#card-7-top") |> Floki.text() =~ "Concept"
    assert html |> Floki.find("#card-7-body") |> Floki.text() =~ "Body"
  end

  test "a titled card without a top is described by its body" do
    card = render_card(%{title?: true, left_actions: []}) |> open()

    assert attribute(card, "aria-describedby") == "card-7-body"
  end

  defp render_layout(assigns) do
    ~H"""
    <.clickable_card id={7} {@layout}>
      <:top>Concept</:top>
      <:title>Project title</:title>
      Body
    </.clickable_card>
    """
    |> rendered_to_string()
    |> Floki.parse_fragment!()
  end

  defp classes(element), do: element |> Floki.attribute("class") |> Enum.join(" ")
  defp children(element), do: Floki.children(element, include_text: false)

  test "the body sits at the bottom of the card by default" do
    html = render_layout(%{__changed__: nil, layout: %{}})

    assert [_] = Floki.find(html, ".mt-auto #card-7-body")
    refute html |> Floki.find("#card-7") |> classes() =~ "subgrid"
  end

  # Each element from the card down to its sections takes the rows of its
  # parent, so the sections sit on the rows of the grid the card is in; the
  # fourth row is for the actions.
  test "a card on subgrid rows lays its top, title and body on its rows" do
    html = render_layout(%{__changed__: nil, layout: %{subgrid: true}})

    [card] = Floki.find(html, "#card-7")
    [column] = children(card)
    [content] = children(column)
    [open] = children(content)
    [top, title, body] = children(open)

    for element <- [card, column],
        do: assert(classes(element) =~ "row-span-4 grid grid-rows-[subgrid]")

    for element <- [content, open],
        do: assert(classes(element) =~ "row-span-3 grid grid-rows-[subgrid]")

    assert Floki.attribute(top, "id") == ["card-7-top"]
    assert Floki.attribute(title, "id") == ["card-7-title"]
    assert [_] = Floki.find(body, "#card-7-body")
    refute classes(body) =~ "mt-auto"
  end
end
