defmodule Systems.Account.Auth.EmailOptOutRaceTest do
  # Two real transactions race, so this runs outside the sandbox and commits.
  use Mica.DataCase, async: false

  import Ecto.Query

  alias Ecto.Adapters.SQL.Sandbox
  alias Ecto.Multi
  alias Mica.Factories
  alias Mica.Repo
  alias Systems.Account
  alias Systems.Account.Auth.Email
  alias Systems.Fund

  setup do
    user = Sandbox.unboxed_run(Repo, fn -> Factories.insert!(:member, %{features: nil}) end)

    on_exit(fn ->
      Sandbox.unboxed_run(Repo, fn ->
        Repo.delete_all(from(p in Fund.PayoutModel, where: p.amount_cents == 4242))
        Repo.delete_all(from(u in Account.User, where: u.id == ^user.id))
      end)
    end)

    %{user: user}
  end

  test "a payout that starts while the opt-out runs makes it refuse", %{user: user} do
    test_pid = self()

    payout_task =
      Task.async(fn ->
        Sandbox.unboxed_run(Repo, fn ->
          Multi.new()
          |> Multi.insert(:payout, %Fund.PayoutModel{
            user_id: user.id,
            amount_cents: 4242,
            status: :pending
          })
          |> Multi.run(:hold, fn _, _ ->
            send(test_pid, :payout_started)

            receive do
              :commit -> {:ok, :committed}
            end
          end)
          |> Repo.commit()
        end)
      end)

    assert_receive :payout_started

    opt_out_task = Task.async(fn -> Sandbox.unboxed_run(Repo, fn -> Email.opt_out(user) end) end)

    refute Task.yield(opt_out_task, 200)
    send(payout_task.pid, :commit)
    Task.await(payout_task)

    assert {:error, :money_in_flight} = Task.await(opt_out_task)
  end
end
