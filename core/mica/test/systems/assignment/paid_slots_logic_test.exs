defmodule Systems.Assignment.PaidSlotsLogicTest do
  @moduledoc """
  The paid-slots `resume_payment` event, called on ParticipantsView's
  handle_event/3 directly (test process → plain Mox + Ecto sandbox).

  The provider uid comes from the client, so resume only accepts a uid among
  the fund's own transactions; any other uid gets the same error as an
  unknown payment and never reaches the payment provider.
  """
  use Mica.DataCase, async: false
  import Mox

  alias Mica.Factories
  alias Systems.Assignment.PaidSlotsLogic
  alias Systems.Assignment.ParticipantsView
  alias Systems.Fund
  alias Systems.License
  alias Systems.Org
  alias Systems.Payment.ProviderMock

  setup :verify_on_exit!

  setup do
    currency = Fund.Factories.create_currency("resume_eur", :legal, "€", 2)
    fund = Fund.Factories.create_fund("resume_fund", currency)
    other_fund = Fund.Factories.create_fund("resume_other_fund", currency)

    user = Factories.insert!(:member, %{creator: true, merchant_uid: "m_resume"})
    grant_pay_in(user)

    own = Fund.Factories.insert_pay_in!(fund, user)
    other = Fund.Factories.insert_pay_in!(other_fund, user)

    %{user: user, fund: fund, own: own, other: other}
  end

  describe "resume_payment" do
    test "redirects to the payment page of the fund's own pay-in", %{
      user: user,
      fund: fund,
      own: own
    } do
      uid = own.transaction_id

      expect(ProviderMock, :get_transaction, fn ^uid ->
        {:ok, %{uid: uid, payment_url: "https://pay.test/#{uid}"}}
      end)

      {:noreply, socket} =
        ParticipantsView.handle_event(
          "resume_payment",
          %{"provider-uid" => uid},
          socket(user, fund)
        )

      assert {:redirect, %{external: "https://pay.test/" <> ^uid}} = socket.redirected
    end

    test "refuses a pay-in of another fund without asking the payment provider", %{
      user: user,
      fund: fund,
      other: other
    } do
      expect(ProviderMock, :get_transaction, 0, fn _ -> flunk("payment provider asked") end)

      {:noreply, socket} =
        ParticipantsView.handle_event(
          "resume_payment",
          %{"provider-uid" => other.transaction_id},
          socket(user, fund)
        )

      assert socket.redirected == nil
      assert_received {:show_flash, %{type: :error}}
    end
  end

  defp socket(user, fund) do
    %Phoenix.LiveView.Socket{
      assigns: %{
        __changed__: %{},
        user: user,
        pool: nil,
        transactions: PaidSlotsLogic.list_transactions(%{fund: fund})
      }
    }
  end

  defp grant_pay_in(user) do
    admin = Factories.insert!(:admin)
    institute = Factories.insert!(:org_node, %{identifier: ["resume_institute"]})
    {:ok, institute} = Org.Public.mark_research_institute(institute, true, admin)
    :ok = Org.Public.add_member(institute, user, admin)
    {:ok, _} = License.Public.grant(user, :pay_in, Date.add(Date.utc_today(), 30), admin)
  end
end
