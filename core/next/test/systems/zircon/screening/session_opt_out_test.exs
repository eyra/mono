defmodule Next.Systems.Zircon.Screening.SessionOptOutTest do
  use Mica.DataCase, async: true

  alias Mica.Factories
  alias Mica.Repo
  alias Next.Systems.Zircon
  alias Systems.Account

  test "opting out deletes the user's screening session" do
    user = Factories.insert!(:member, %{features: nil})
    tool = Factories.insert!(:zircon_screening_tool)

    session =
      Repo.insert!(%Zircon.Screening.SessionModel{
        identifier: "opt_out_test",
        user_id: user.id,
        tool_id: tool.id
      })

    assert {:ok, _} = Account.Auth.Email.opt_out(user)
    assert Repo.get(Zircon.Screening.SessionModel, session.id) == nil
    assert Repo.get(Zircon.Screening.ToolModel, tool.id)
  end
end
