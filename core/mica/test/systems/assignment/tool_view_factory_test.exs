defmodule Systems.Assignment.ToolViewFactoryTest do
  use Mica.DataCase

  alias Frameworks.Concept.LiveContext
  alias Systems.Assignment.ToolViewFactory

  test "a Feldspar tool opens in the modal with only a close button" do
    tool_ref = Factories.insert!(:tool_ref, %{feldspar_tool: Factories.build(:feldspar_tool)})

    assert %LiveNest.Modal{style: :max} = prepare_modal(tool_ref)
  end

  test "other tools open in the modal with a toolbar" do
    alliance = Factories.insert!(:tool_ref, %{alliance_tool: Factories.build(:alliance_tool)})
    document = Factories.insert!(:tool_ref, %{document_tool: Factories.build(:document_tool)})

    assert [%LiveNest.Modal{style: :full}, %LiveNest.Modal{style: :full}] =
             Enum.map([alliance, document], &prepare_modal/1)
  end

  defp prepare_modal(tool_ref) do
    ToolViewFactory.prepare_modal(tool_ref, LiveContext.new(%{}), "tool_modal")
  end
end
