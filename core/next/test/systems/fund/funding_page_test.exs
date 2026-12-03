defmodule Next.Systems.Fund.FundingPageTest do
  use NextWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  alias Systems.Fund

  @deposit_button "[phx-click='deposit_money']"
  @new_fund_button "[phx-click='create_fund']"
  @edit_button "[phx-click='edit_fund']"

  setup do
    currency = Fund.Factories.create_currency("funding_page_euro", :legal, "€", 2)
    Fund.Factories.create_bank_account("funding_page_bank", {:static, "bank"}, currency)
    {:ok, currency: currency}
  end

  describe "as a member" do
    setup [:login_as_member]

    test "can't open the page", %{conn: conn} do
      assert {:error, {:redirect, %{to: "/access_denied"}}} = live(conn, ~m"/funding")
    end
  end

  describe "as a creator" do
    setup [:login_as_creator, :create_owned_fund]

    test "shows the fund without a deposit control", %{conn: conn, fund: fund} do
      {:ok, view, html} = live(conn, ~m"/funding")

      assert html =~ fund.name
      refute has_element?(view, @deposit_button)
    end

    test "creates a fund", %{conn: conn, user: user, currency: currency} do
      {:ok, view, _html} = live(conn, ~m"/funding")

      view |> element(@new_fund_button) |> render_click()

      assert view |> element("#fund_form") |> render() =~ "€funding_page_euro"

      view
      |> form("#fund_form", model: %{name: "New research fund", virtual_icon: "🧪"})
      |> render_submit()

      assert render(view) =~ "New research fund"
      refute has_element?(view, "#fund_form")

      assert %Fund.Model{icon: {:emoji, "🧪"}, currency_id: currency_id} =
               user |> Fund.Public.list_owned() |> Enum.find(&(&1.name == "New research fund"))

      assert currency_id == currency.id
    end

    test "a crafted currency option keeps the selected currency", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~m"/funding")
      view |> element(@new_fund_button) |> render_click()
      view |> element("#fund_form [phx-click='toggle_options']") |> render_click()
      option = element(view, "#fund_form [phx-click='option_click']")

      render_click(option, %{"item" => "abc"})
      render_click(option, %{"item" => "7"})

      assert view |> element("#fund_form") |> render() =~ "€funding_page_euro"
    end

    test "edits a fund", %{conn: conn, fund: fund} do
      {:ok, view, _html} = live(conn, ~m"/funding")

      view |> element(@edit_button) |> render_click()

      view
      |> form("#fund_form", model: %{name: "Renamed fund", virtual_icon: "💶"})
      |> render_submit()

      assert render(view) =~ "Renamed fund"
      refute has_element?(view, "#fund_form")
      assert %Fund.Model{name: "Renamed fund", icon: {:emoji, "💶"}} = Mica.Repo.reload!(fund)
    end

    test "a crafted event can't edit a fund the creator doesn't own", %{conn: conn} do
      currency = Fund.Factories.create_currency("funding_page_other", :legal, "€", 2)
      other_fund = Fund.Factories.create_fund("funding_page_other_fund", currency)
      {:ok, view, _html} = live(conn, ~m"/funding")

      render_click(view, "select_fund", %{"item" => "#{other_fund.id}"})
      render_click(view, "edit_fund", %{})

      refute render(view) =~ other_fund.name
      assert %Fund.Model{name: "funding_page_other_fund"} = Mica.Repo.reload!(other_fund)
    end

    test "a crafted event with a malformed fund id changes nothing", %{conn: conn, fund: fund} do
      {:ok, view, _html} = live(conn, ~m"/funding")

      render_click(view, "select_fund", %{"item" => "abc"})
      render_click(view, "select_fund", %{"item" => 1})

      assert render(view) =~ fund.name
    end

    test "a crafted deposit event changes nothing", %{conn: conn, fund: fund} do
      {:ok, view, _html} = live(conn, ~m"/funding")
      credit_before = available_credit(fund)

      render_click(view, "deposit_money", %{})

      refute has_element?(view, "#deposit_form")
      assert available_credit(fund) == credit_before
    end
  end

  describe "as a creator, without any bank account" do
    setup [:login_as_creator]

    setup do
      Mica.Repo.delete_all(Fund.BankAccountModel)
      :ok
    end

    test "a new fund says what to fix", %{conn: conn, user: user} do
      {:ok, view, _html} = live(conn, ~m"/funding")

      view |> element(@new_fund_button) |> render_click()

      html =
        view
        |> form("#fund_form", model: %{name: "Fund without currency", virtual_icon: "🧪"})
        |> render_submit()

      assert html =~ "No currency is available yet."
      assert Fund.Public.list_owned(user) == []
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
