defmodule Systems.Account.Auth.EmailOptOutTest do
  use Mica.DataCase, async: true

  import Ecto.Query

  alias Mica.Factories
  alias Mica.Repo
  alias Systems.Account
  alias Systems.Account.Auth.Email
  alias Systems.Bookkeeping
  alias Systems.Consent
  alias Systems.Fund
  alias Systems.Lab
  alias Systems.Notify
  alias Systems.Org

  # Without features, so each test only proves the table it fills.
  defp insert_user, do: Factories.insert!(:member, %{features: nil})

  defp count(table, column, user_id) do
    from(row in table, where: field(row, ^column) == ^user_id) |> Repo.aggregate(:count)
  end

  defp assert_opted_out(user) do
    assert {:ok, _} = Email.opt_out(user)
    assert Repo.get(Account.User, user.id) == nil
  end

  describe "opt_out/1 deletes the user's own rows" do
    test "user_features" do
      user = Factories.insert!(:member)
      assert count("user_features", :user_id, user.id) == 1

      assert_opted_out(user)
      assert count("user_features", :user_id, user.id) == 0
    end

    test "lab_reservations" do
      user = insert_user()
      time_slot = Factories.insert!(:time_slot)

      Repo.insert!(%Lab.ReservationModel{
        user_id: user.id,
        time_slot_id: time_slot.id,
        status: :reserved
      })

      assert_opted_out(user)
      assert count("lab_reservations", :user_id, user.id) == 0
    end

    test "org_users" do
      user = insert_user()
      org = Factories.insert!(:org_node, %{identifier: ["opt_out_test"]})
      Repo.insert!(%Org.UserAssociation{org_id: org.id, user_id: user.id})

      assert_opted_out(user)
      assert count("org_users", :user_id, user.id) == 0
      assert Repo.get(Org.NodeModel, org.id)
    end

    test "data_donation_user_data" do
      user = insert_user()
      now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

      Repo.insert_all("data_donation_user_data", [
        %{user_id: user.id, inserted_at: now, updated_at: now}
      ])

      assert_opted_out(user)
      assert count("data_donation_user_data", :user_id, user.id) == 0
    end

    test "notify_event about the user, detaching events they acted in" do
      user = insert_user()
      other = insert_user()

      Repo.insert!(%Notify.EventModel{type: "test", subject_user_id: user.id})

      acted =
        Repo.insert!(%Notify.EventModel{
          type: "test",
          subject_user_id: other.id,
          actor_user_id: user.id
        })

      assert_opted_out(user)
      assert count("notify_event", :subject_user_id, user.id) == 0
      assert %{actor_user_id: nil} = Repo.get(Notify.EventModel, acted.id)
    end
  end

  describe "opt_out/1 detaches financial records" do
    test "transactions" do
      user = insert_user()
      fund = Factories.insert!(:fund, %{name: "opt_out_test"})

      transaction =
        Repo.insert!(%Fund.TransactionModel{
          transaction_id: "tx",
          status: :completed,
          idempotence_key: Ecto.UUID.generate(),
          invoice_id: "invoice",
          subject_count: 1,
          user_id: user.id,
          target_fund_id: fund.id
        })

      assert_opted_out(user)
      assert %{user_id: nil} = Repo.get(Fund.TransactionModel, transaction.id)
    end

    test "settled fund_payouts" do
      user = insert_user()

      completed =
        Repo.insert!(%Fund.PayoutModel{user_id: user.id, amount_cents: 100, status: :completed})

      failed =
        Repo.insert!(%Fund.PayoutModel{user_id: user.id, amount_cents: 100, status: :failed})

      assert_opted_out(user)
      assert %{user_id: nil} = Repo.get(Fund.PayoutModel, completed.id)
      assert %{user_id: nil} = Repo.get(Fund.PayoutModel, failed.id)
    end

    test "settled fund_donations" do
      user = insert_user()

      donation =
        Repo.insert!(%Fund.DonationModel{user_id: user.id, amount_cents: 100, status: :completed})

      assert_opted_out(user)
      assert %{user_id: nil} = Repo.get(Fund.DonationModel, donation.id)
    end
  end

  describe "opt_out/1 refuses while money is in flight" do
    test "a pending payout" do
      user = insert_user()
      Repo.insert!(%Fund.PayoutModel{user_id: user.id, amount_cents: 100, status: :pending})

      assert {:error, :money_in_flight} = Email.opt_out(user)
      assert Repo.get(Account.User, user.id)
    end

    test "a failed payout whose funds already moved" do
      user = insert_user()

      Repo.insert!(%Fund.PayoutModel{
        user_id: user.id,
        amount_cents: 100,
        status: :failed,
        funds_committed_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
      })

      assert {:error, :money_in_flight} = Email.opt_out(user)
      assert Repo.get(Account.User, user.id)
    end

    test "a pending donation" do
      user = insert_user()
      Repo.insert!(%Fund.DonationModel{user_id: user.id, amount_cents: 100, status: :pending})

      assert {:error, :money_in_flight} = Email.opt_out(user)
      assert Repo.get(Account.User, user.id)
    end
  end

  describe "opt_out/1 keeps consent signatures" do
    setup do
      user = insert_user()
      signature = Factories.insert!(:consent_signature, %{user: user})
      %{user: user, signature: signature}
    end

    test "detaches the signature", %{user: user, signature: signature} do
      assert_opted_out(user)
      assert %{user_id: nil} = Repo.get(Consent.SignatureModel, signature.id)
    end

    test "the signed revision stays locked", %{user: user, signature: signature} do
      assert_opted_out(user)

      revision = Repo.get!(Consent.RevisionModel, signature.revision_id)
      changeset = Consent.RevisionModel.changeset(revision, %{source: "rewritten"})

      assert {:error, :validate, :locked, _} = Consent.Public.update_revision(changeset)
    end
  end

  describe "opt_out/1 refuses while a reward holds a fund's money" do
    setup {Systems.Assignment.TestHelper, :completable_participation}

    test "a reserved reward, leaving the fund's reserve as it was", %{
      user: user,
      assignment: %{fund: %{id: fund_id}}
    } do
      reserve_before = reserve(fund_id)

      assert {:error, :open_rewards} = Email.opt_out(user)
      assert Repo.get(Account.User, user.id)
      assert count(Fund.RewardModel, :user_id, user.id) == 1
      assert reserve(fund_id) == reserve_before
    end

    test "a reward pending approval", %{user: user, idempotence_key: key} do
      {:ok, %{status: :pending_approval}} = Fund.TestHelper.mark_pending_approval(key)

      assert {:error, :open_rewards} = Email.opt_out(user)
    end

    test "an approved reward", %{user: user, idempotence_key: key} do
      {:ok, %{status: :approved}} = Fund.TestHelper.approve_reward(key)

      assert {:error, :open_rewards} = Email.opt_out(user)
    end

    test "not a rejected reward", %{user: user, idempotence_key: key} do
      {:ok, %{status: :rejected}} = Fund.TestHelper.reject_reward(key)

      assert_opted_out(user)
    end
  end

  defp reserve(fund_id) do
    %{pending: pending} = Fund.Public.get!(fund_id)
    Bookkeeping.AccountModel.balance(pending)
  end
end
