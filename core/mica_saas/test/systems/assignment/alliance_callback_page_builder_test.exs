defmodule MicaSaas.Systems.Assignment.AllianceCallbackPageBuilderTest do
  use Mica.DataCase
  alias Systems.Assignment.AllianceCallbackPageBuilder

  setup do
    workflow = Factories.insert!(:workflow, %{})
    tool = Factories.insert!(:alliance_tool)

    Factories.insert!(:workflow_item, %{
      workflow: workflow,
      tool_ref: Factories.insert!(:tool_ref, %{alliance_tool: tool}),
      title: "Survey",
      position: 0
    })

    crew = Factories.insert!(:crew)
    Factories.insert!(:assignment, %{workflow: workflow, crew: crew})

    %{tool: tool, crew: crew}
  end

  test "the callback page builds for a user who is no participant", %{tool: tool} do
    user = Factories.insert!(:member)

    assert %{title: "Survey", state: :expired} =
             AllianceCallbackPageBuilder.view_model(tool, %{current_user: user})
  end

  test "the callback page builds for a participant", %{tool: tool, crew: crew} do
    user = Factories.insert!(:member)
    Factories.insert!(:crew_member, %{crew: crew, user: user})

    assert %{title: "Survey", state: :participant} =
             AllianceCallbackPageBuilder.view_model(tool, %{current_user: user})
  end
end
