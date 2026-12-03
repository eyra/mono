defmodule Next.Systems.Fund.FundingPageTest do
  use NextWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  alias Systems.Fund

  @deposit_button "[phx-click='deposit_money']"

  setup do
    currency = Fund.Factories.create_currency("funding_page_euro", :legal, "€", 2)
    Fund.Factories.create_bank_account("funding_page_bank", {:static, "bank"}, currency)
    {:ok, currency: currency}
  end

  describe "as a creator" do
    setup [:login_as_creator, :create_owned_fund]

    test "shows the fund without a deposit control", %{conn: conn, fund: fund} do
      {:ok, view, html} = live(conn, ~m"/funding")

      assert html =~ fund.name
      refute has_element?(view, @deposit_button)
    end

    test "a crafted deposit event changes nothing", %{conn: conn, fund: fund} do
      {:ok, view, _html} = live(conn, ~m"/funding")
      credit_before = available_credit(fund)

      render_click(view, "deposit_money", %{})

      refute has_element?(view, "#deposit_form")
      assert available_credit(fund) == credit_before
    end
  end

  describe "as a system admin" do
    setup [:login_as_admin, :create_owned_fund]

    test "makes a test deposit", %{conn: conn, fund: fund} do
      {:ok, view, _html} = live(conn, ~m"/funding")
      credit_before = available_credit(fund)

      view |> element(@deposit_button) |> render_click()

      view
      |> form("#deposit_form", deposit_model: %{amount: "2500", reference: "admin-deposit"})
      |> render_submit()

      assert available_credit(fund) == credit_before + 2500
    end
  end

  describe "as a system admin, for a currency without a bank account" do
    setup [:login_as_admin]

    setup %{user: user} do
      currency = Fund.Factories.create_currency("funding_page_no_bank", :legal, "€", 2)
      fund = Fund.Factories.create_fund("funding_page_no_bank_fund", currency)
      :ok = Mica.Authorization.assign_role(user, fund, :owner)
      {:ok, fund: fund}
    end

    test "says what to fix", %{conn: conn, fund: fund} do
      {:ok, view, _html} = live(conn, ~m"/funding")
      credit_before = available_credit(fund)

      view |> element(@deposit_button) |> render_click()

      html =
        view
        |> form("#deposit_form", deposit_model: %{amount: "2500", reference: "no-bank"})
        |> render_submit()

      assert html =~ "This currency has no bank account yet."
      assert available_credit(fund) == credit_before
    end
  end

  defp create_owned_fund(%{user: user, currency: currency}) do
    fund = Fund.Factories.create_fund("funding_page_fund", currency)
    :ok = Mica.Authorization.assign_role(user, fund, :owner)
    {:ok, fund: fund}
  end

  defp available_credit(%Fund.Model{available: available}) do
    %{balance_credit: credit} = Mica.Repo.reload!(available)
    credit
  end
end
