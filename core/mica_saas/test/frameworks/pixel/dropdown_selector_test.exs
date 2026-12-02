defmodule MicaSaas.Frameworks.Pixel.DropdownSelectorTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias Frameworks.Pixel.DropdownSelector

  @options [
    %{id: 1, label: "Euro"},
    %{id: 2, label: "US Dollar"},
    %{id: 3, label: "British Pound"}
  ]

  defp render_open do
    %{
      id: "currency",
      options: @options,
      selected_option_index: 0,
      selector_text: "Euro",
      background: :light,
      debounce: 0,
      show_options?: true,
      warning: nil,
      myself: %Phoenix.LiveComponent.CID{cid: 1}
    }
    |> DropdownSelector.render()
    |> rendered_to_string()
    |> Floki.parse_fragment!()
  end

  describe "the open list" do
    test "shows every option" do
      text = Floki.text(render_open())

      for %{label: label} <- @options, do: assert(text =~ label)
    end

    # A dialog's scroll area clips an absolutely positioned list.
    test "unfolds in the flow instead of over the content" do
      assert Floki.find(render_open(), ".absolute") == []
    end
  end
end
