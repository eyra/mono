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

  defp bottom_body(assigns) do
    ~H"""
    <.clickable_card id={7} {@position}>
      <:title>Project title</:title>
      Body
    </.clickable_card>
    """
    |> rendered_to_string()
    |> Floki.parse_fragment!()
    |> Floki.find(".mt-auto #card-7-body")
  end

  test "the body sits at the bottom of the card by default" do
    assert [_] = bottom_body(%{__changed__: nil, position: %{}})
  end

  test "a body at the top follows the title, so a longer body only grows downwards" do
    assert [] = bottom_body(%{__changed__: nil, position: %{body_position: :top}})
  end
end
