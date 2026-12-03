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
    payout =
      Multi.new()
      |> Multi.insert(:payout, %Fund.PayoutModel{
        user_id: user.id,
        amount_cents: 4242,
        status: :pending
      })

    assert {:error, :money_in_flight} = opt_out_during(payout, user)
  end

  test "a rejected reward approved while the opt-out runs makes it refuse", %{user: user} do
    %{idempotence_key: key} = reward = rejected_reward(user)

    approval = Fund.Public.approve_reward(Multi.new(), reward)

    assert {:error, :open_rewards} = opt_out_during(approval, user)

    assert %{status: :approved} =
             Sandbox.unboxed_run(Repo, fn -> Fund.Public.get_reward(key, []) end)
  end

  # Runs `multi` up to its commit, opts the user out meanwhile, then commits it.
  defp opt_out_during(%Multi{} = multi, user) do
    test_pid = self()

    holder =
      Task.async(fn -> Sandbox.unboxed_run(Repo, fn -> commit_when_told(multi, test_pid) end) end)

    assert_receive :holding

    opt_out = Task.async(fn -> Sandbox.unboxed_run(Repo, fn -> Email.opt_out(user) end) end)

    refute Task.yield(opt_out, 200)
    send(holder.pid, :commit)
    assert {:ok, _} = Task.await(holder)

    Task.await(opt_out)
  end

  defp commit_when_told(%Multi{} = multi, test_pid) do
    multi
    |> Multi.run(:hold, fn _, _ -> hold(test_pid) end)
    |> Repo.commit()
  end

  defp hold(test_pid) do
    send(test_pid, :holding)

    receive do
      :commit -> {:ok, :committed}
    end
  end

  defp rejected_reward(%{id: user_id} = user) do
    name = "opt_out_race_#{System.unique_integer([:positive])}"

    {fund, reward} =
      Sandbox.unboxed_run(Repo, fn ->
        currency = Fund.Factories.create_currency(name, :legal, "ƒ", 2)
        fund = Fund.Factories.create_fund(name, currency)
        key = "user:#{user_id},fund:#{fund.id},opt_out_race"
        {:ok, _} = Fund.Public.create_reward(fund, 1000, user, key)
        {:ok, %{status: :rejected}} = Fund.TestHelper.reject_reward(key)
        {fund, Fund.Public.get_reward(key, Fund.RewardModel.preload_graph(:full))}
      end)

    on_exit(fn -> Sandbox.unboxed_run(Repo, fn -> delete_fund(fund) end) end)

    reward
  end

  defp delete_fund(%{
         id: fund_id,
         fund_id: available_id,
         reserve_id: reserve_id,
         auth_node_id: auth_node_id,
         currency: %{id: currency_id, label_bundle_id: bundle_id}
       }) do
    entry_ids =
      from(l in "book_entry_lines",
        where: l.account_id in ^[available_id, reserve_id],
        select: l.entry_id
      )
      |> Repo.all()

    account_ids =
      from(l in "book_entry_lines", where: l.entry_id in ^entry_ids, select: l.account_id)
      |> Repo.all()

    Repo.delete_all(from(r in "fund_rewards", where: r.fund_id == ^fund_id))
    Repo.delete_all(from(l in "book_entry_lines", where: l.entry_id in ^entry_ids))
    Repo.delete_all(from(e in "book_entries", where: e.id in ^entry_ids))
    Repo.delete_all(from(f in "funds", where: f.id == ^fund_id))

    Repo.delete_all(
      from(a in "book_accounts",
        where: a.id in ^Enum.uniq([available_id, reserve_id | account_ids])
      )
    )

    Repo.delete_all(from(n in "authorization_nodes", where: n.id == ^auth_node_id))
    Repo.delete_all(from(c in "currencies", where: c.id == ^currency_id))
    Repo.delete_all(from(i in "text_items", where: i.bundle_id == ^bundle_id))
    Repo.delete_all(from(b in "text_bundles", where: b.id == ^bundle_id))
  end
end
