defmodule Frameworks.Pixel.AlertBannerTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias Frameworks.Pixel.AlertBanner

  defp button_classes(face) do
    render_component(&AlertBanner.action/1,
      title: "New members available",
      button: %{action: %{type: :send, event: "manage"}, face: face}
    )
    |> Floki.parse_fragment!()
    |> Floki.find(".bg-tertiary .prism-button")
    |> Floki.attribute("class")
    |> hd()
    |> String.split()
  end

  describe "action" do
    test "a primary button on the yellow banner is black" do
      assert button_classes(%{type: :primary, label: "Manage members"}) == [
               "prism-button",
               "prism-button--primary",
               "prism-button--neutral"
             ]
    end

    test "a primary button keeps the tone it was given" do
      assert "prism-button--danger" in button_classes(%{
               type: :primary,
               label: "Delete",
               tone: :danger
             })
    end

    test "a secondary button keeps its look" do
      assert button_classes(%{type: :secondary, label: "Later"}) == [
               "prism-button",
               "prism-button--secondary"
             ]
    end
  end
end
