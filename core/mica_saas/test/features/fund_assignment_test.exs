defmodule MicaSaasWeb.Features.FundAssignmentTest do
  @moduledoc """
  Wallaby version of the Playwright `fund_assignment.spec.ts` (UC-OPP-01).

  Researcher signs in → creates project + questionnaire item → navigates to
  the Participants tab → opens PayInRequestForm → fills aim / reward / slots →
  confirms → clicks through the local payment simulator → sees the
  `:completed` transaction card.

  Lives in Wallaby (not Playwright) because the payment provider is mocked
  via Mox. Playwright E2E targets real deployments; on the OPP-sandbox
  staging it cannot run this flow without a brittle session-mutating
  override. Wallaby runs in-process against the Mox `ProviderMock` so it's
  deterministic and works on every dev/CI run.
  """

  use MicaSaasWeb.FeatureCase

  import Mox

  alias Systems.License
  alias Systems.Org
  alias Systems.Payment.ProviderMock
  alias Systems.Pool

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    Factories.insert!(:currency_ledger, %{currency: :EUR})
    :ok
  end

  @card_selector "[data-testid^='card_']"
  # A project also shows its Data card; unlike that one, an item's card has actions.
  @item_card_selector "[id^='card-']:has([data-testid^='show_more__action__card_']) [data-testid^='card_']"

  @tag :feature
  feature "researcher can assign budget to a questionnaire and complete local payment",
          %{session: session} do
    # Provider mock: payment_url points to the in-app local simulator
    # (`/payment/local/<uid>`), available in test env via
    # `enable_e2e_support: true`. The simulator's `Complete` button
    # synchronously calls `Fund.Public.complete_transaction/1` and
    # redirects back to the assignment.
    ProviderMock
    |> stub(:get_merchant, fn _uid ->
      {:ok, %{uid: "merchant-1", status: "active", kyc_level: 100, kyc_status: "verified"}}
    end)
    |> stub(:create_transaction, fn _request ->
      uid = Ecto.UUID.generate()

      {:ok,
       %{
         uid: uid,
         payment_url: "/payment/local/#{uid}",
         status: "created",
         amount: 5000
       }}
    end)

    password = Factories.valid_user_password()

    researcher =
      Factories.insert!(:member, %{
        password: password,
        confirmed_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second),
        creator: true,
        # Pre-populated so create_pay_in skips ensure_merchant_for and
        # uses the mocked `get_merchant/1` path.
        merchant_uid: "merchant-1"
      })

    give_pay_in_grounds(researcher)

    session
    |> visit("/user/signin?tab=creator")
    |> fill_in(Query.css("[data-testid='signin-email-input']"), with: researcher.email)
    |> fill_in(Query.css("[data-testid='signin-password-input']"), with: password)
    |> click(Query.css("[data-testid='signin-submit-button']"))
    |> assert_connected("[data-testid='create-first-project-button']")
    |> click(Query.css("[data-testid='create-first-project-button']"))
    |> assert_has(Query.css(@card_selector, count: 1))
    |> click(Query.css(@card_selector))
    |> assert_has(Query.css("[data-testid='add-item-button']"))
    |> click(Query.css("[data-testid='add-item-button']"))
    |> assert_has(Query.css("[data-testid='selector-item-questionnaire']"))
    |> click(Query.css("[data-testid='selector-item-questionnaire']"))
    |> click(Query.css("[data-testid='create-item-button']"))
    |> assert_has(Query.css(@item_card_selector, count: 1))
    |> click(Query.css(@item_card_selector))
    |> click_tab("assignment-tab-participants")
    |> assert_has(Query.css("[data-testid='pay-add-participants-button']"))
    |> click(Query.css("[data-testid='pay-add-participants-button']"))
    |> fill_in(Query.css("[data-testid='pay-in-request-form-aim-input']"),
      with: "Wallaby fund test"
    )
    |> fill_in(Query.css("[data-testid='pay-in-request-form-reward-input']"), with: "5.00")
    |> fill_in(Query.css("[data-testid='pay-in-request-form-slots-input']"), with: "10")
    |> click(Query.css("[data-testid='pay-in-request-form-confirm-button']"))
    |> assert_has(Query.css("[data-testid='local-payment-complete-button']"))
    |> click(Query.css("[data-testid='local-payment-complete-button']"))
    |> assert_has(Query.css("[data-testid='transaction-card-completed']"))
  end

  # A member of a research institute with the Pay-in license, so the pay-in
  # check (`License.Public.check/4`) lets the pay-in go ahead, and on the Panl
  # pool's researcher list, so the dialog offers the questionnaire.
  defp give_pay_in_grounds(researcher) do
    admin = Factories.insert!(:admin, %{email: "admin1@example.org"})
    institute = Factories.insert!(:org_node, %{identifier: ["fund_assignment_institute"]})
    {:ok, institute} = Org.Public.mark_research_institute(institute, true, admin)
    :ok = Org.Public.add_member(institute, researcher, admin)

    {:ok, _} =
      License.Public.grant(researcher, :pay_in, Date.add(Date.utc_today(), 30), admin)

    :ok = Pool.Public.add_researcher(Pool.Assembly.get_or_create_panl(), researcher, admin)
  end
end
