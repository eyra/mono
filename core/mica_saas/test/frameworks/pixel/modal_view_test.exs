defmodule MicaSaas.Frameworks.Pixel.ModalViewTest do
  use ExUnit.Case, async: true

  import Phoenix.Component
  import Phoenix.LiveViewTest

  alias Frameworks.Pixel.ModalView

  def body(assigns), do: ~H"<p>Body</p>"

  defp render_modal(style, options \\ []) do
    element = LiveNest.Element.prepare_component(:modal_body, &__MODULE__.body/1, options)
    modal = %LiveNest.Modal{style: style, visible: true, element: element, options: []}

    render_component(&ModalView.frame/1, modal: modal, socket: nil, toolbar_buttons: [])
    |> Floki.parse_fragment!()
  end

  # The classes of the element `selector` finds
  defp classes(html, selector) do
    html |> Floki.find(selector) |> Floki.attribute("class") |> hd() |> String.split()
  end

  defp body_classes(html) do
    classes(html, "[data-testid='modal-body']")
  end

  defp box_classes(html, frame) do
    classes(html, ".#{frame} > div")
  end

  for {style, frame} <- [max: "modal-max", full: "modal-full"] do
    test "#{style}: a small margin to the screen edge up to 2xl, the large one from there" do
      margin = render_modal(unquote(style)) |> classes(".#{unquote(frame)}")

      assert ["p-4", "2xl:p-20"] == Enum.filter(margin, &String.match?(&1, ~r/^(\w+:)?p[xy]?-/))
    end

    test "#{style}: only the white box pads the modal, the body has no padding of its own" do
      assert [] ==
               render_modal(unquote(style))
               |> body_classes()
               |> Enum.filter(&String.match?(&1, ~r/^(\w+:)?p[xy]?-/))
    end

    test "#{style}: the body scrolls only when its content overflows" do
      body = render_modal(unquote(style)) |> body_classes()

      assert "overflow-y-auto" in body
      refute "overflow-y-scroll" in body
      assert ["flex-1", "min-h-0"] -- body == []
    end
  end

  test "max: the white box pads every edge, small up to 2xl and larger from there" do
    box = render_modal(:max) |> box_classes("modal-max")

    assert Enum.sort(["p-4", "2xl:p-8"]) == box_padding_classes(box)
  end

  # The toolbar row is 56px high with its Close button in the middle, so padding under it
  # left far more space below Close than at the other edges (Flux 10612142800)
  test "full: no bottom padding below the toolbar up to 2xl, a small one from there" do
    box = render_modal(:full) |> box_classes("modal-full")

    assert Enum.sort(["px-4", "pt-4", "2xl:px-8", "2xl:pt-8", "2xl:pb-4"]) ==
             box_padding_classes(box)
  end

  test "max: only a close button above the body without a title" do
    html = render_modal(:max)

    assert [] == Floki.find(html, "[data-testid='toolbar']")
    assert [_close] = Floki.find(html, ".modal-max [phx-click='close_modal']")
    # An empty title would still take its margin
    assert [] == Floki.find(html, ".modal-max .flex-grow > *")
  end

  test "max: no title above the body when the title is blank" do
    html = render_modal(:max, title: "")

    assert [] == Floki.find(html, ".modal-max .flex-grow > *")
  end

  test "max: the title above the body when there is one" do
    html = render_modal(:max, title: "Data donation")

    assert html |> Floki.find(".modal-max") |> Floki.text() =~ "Data donation"
  end

  test "full: the toolbar has no padding of its own" do
    [toolbar] = render_modal(:full) |> Floki.find("[data-testid='toolbar'] > div")

    assert [] == padding_classes(toolbar)
  end

  test "a toolbar outside a modal keeps its own padding" do
    [toolbar] =
      render_component(Frameworks.Pixel.Toolbar, id: "toolbar", buttons: [])
      |> Floki.parse_fragment!()
      |> Floki.find("[data-testid='toolbar'] > div")

    assert ["px-4", "sm:px-8"] == padding_classes(toolbar)
  end

  defp padding_classes(element) do
    element
    |> Floki.attribute("class")
    |> Enum.flat_map(&String.split/1)
    |> Enum.filter(&String.match?(&1, ~r/^(\w+:)?p[xy]?-/))
  end

  defp box_padding_classes(classes) do
    classes |> Enum.filter(&String.match?(&1, ~r/^(\w+:)?p[trblxy]?-/)) |> Enum.sort()
  end
end
