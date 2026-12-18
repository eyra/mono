defmodule Next.Systems.Graphite.QueriesTest do
  use Mica.DataCase

  alias Next.Systems.Graphite

  test "tool_ids/1 finds the Graphite tools of an assignment through the registry columns" do
    challenge = Graphite.Factories.create_challenge()
    %{id: tool_id} = Graphite.Factories.add_tool(challenge)
    _other_challenges_tool = Graphite.Factories.add_tool(Graphite.Factories.create_challenge())

    assert challenge |> Graphite.Queries.tool_ids() |> Repo.all() == [tool_id]
  end
end
