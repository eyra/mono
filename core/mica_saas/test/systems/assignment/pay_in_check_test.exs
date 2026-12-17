defmodule MicaSaas.Systems.Assignment.PayInCheckTest do
  @moduledoc """
  The pay-in check on the assignment's Participants tab (UC-LINK-03): adding
  participants, confirming a pay-in and resuming a payment each go ahead only
  for a researcher who is a member of a research institute, has the Pay-in
  license and, when the study's template targets a pool, is on that pool's
  researcher list. Otherwise a dialog shows every reason and nothing is charged.
  """

  use MicaSaasWeb.ConnCase, async: false
  import Phoenix.LiveViewTest
  import Mox

  alias Mica.Factories
  alias Mica.Repo
  alias Systems.Assignment
  alias Systems.Fund
  alias Systems.License
  alias Systems.Org
  alias Systems.Payment.ProviderMock
  alias Systems.Pool
  alias Systems.Project

  setup :set_mox_global
  setup :verify_on_exit!

  @add_button "[data-testid='pay-add-participants-button']"
  @resume_button "[data-testid='resume-payment-button']"
  @confirm_form "form[phx-submit='confirm']"
  @dialog "[data-testid='pay-in-blocked']"
  @reason "[data-testid='pay-in-blocked-reason']"
  @inline_reasons "[data-testid='pay-in-reasons']"
  @helpdesk_button "[data-testid='pay-in-helpdesk-button']"
  @request %{
    "aim_of_study" => "Ten-participant test with a valid aim-of-study text.",
    "subject_reward" => "5.00",
    "subject_count" => "10"
  }

  setup %{conn: conn} do
    ensure_currency_ledger(:EUR)

    admin = Factories.insert!(:admin, %{email: "admin1@example.org"})
    institute = Factories.insert!(:org_node, %{identifier: ["pay_in_check_institute"]})
    {:ok, institute} = Org.Public.mark_research_institute(institute, true, admin)

    researcher = Factories.insert!(:creator, %{merchant_uid: "m_pay_in_check"})
    :ok = Pool.Public.add_researcher(Pool.Assembly.get_or_create_panl(), researcher, admin)

    {:ok, %{project: project}} = Project.Assembly.create("Project", researcher, :empty)

    {:ok, %{project_item: %{assignment_id: assignment_id}}} =
      Project.Assembly.create_item(:questionnaire, "Study", project.root, researcher)

    stub(ProviderMock, :get_merchant, fn _uid ->
      {:ok,
       %{uid: "m_pay_in_check", status: "active", kyc_level: 100, compliance_status: "verified"}}
    end)

    stub(ProviderMock, :create_transaction, fn _request ->
      uid = Ecto.UUID.generate()
      {:ok, %{uid: uid, payment_url: "/payment/local/#{uid}", status: "created"}}
    end)

    %{
      conn: conn,
      admin: admin,
      institute: institute,
      researcher: researcher,
      project: project,
      assignment_id: assignment_id
    }
  end

  describe "a researcher who meets every condition" do
    setup :give_grounds

    test "opens the pay-in form and is sent to the payment provider",
         %{conn: conn, researcher: researcher, assignment_id: assignment_id} do
      view = open_participants(conn, researcher, assignment_id)

      view |> element(@add_button) |> render_click()

      refute has_element?(view, @dialog)

      assert {:error, {:redirect, %{to: "/payment/local/" <> _}}} =
               view |> form(@confirm_form, pay_in_request: @request) |> render_submit()
    end

    test "pays in, and the transaction records the license and membership",
         %{conn: conn, researcher: researcher, assignment_id: assignment_id} = context do
      view = open_participants(conn, researcher, assignment_id)

      view |> element(@add_button) |> render_click()
      view |> form(@confirm_form, pay_in_request: @request) |> render_submit()

      assert_recorded_grounds(context)
    end

    test "pays in €0, and the transaction records the license and membership",
         %{conn: conn, researcher: researcher, assignment_id: assignment_id} = context do
      view = open_participants(conn, researcher, assignment_id)

      view |> element(@add_button) |> render_click()

      view
      |> form(@confirm_form, pay_in_request: %{@request | "subject_reward" => "0"})
      |> render_submit()

      assert %{status: :completed} = assert_recorded_grounds(context)
    end
  end

  describe "a researcher who misses a condition" do
    test "sees every reason in a dialog and no pay-in form when missing several",
         %{conn: conn, researcher: researcher, assignment_id: assignment_id} do
      view = open_participants(conn, researcher, assignment_id)

      view |> element(@add_button) |> render_click()

      assert has_element?(view, @dialog)

      assert reasons(view) == [
               License.Reason.text(:no_research_institute),
               License.Reason.text({:no_license, :pay_in})
             ]

      assert has_element?(view, @helpdesk_button)
      refute has_element?(view, @inline_reasons)
      refute has_element?(view, @confirm_form)
    end

    test "can tap the button again and sees the dialog again",
         %{conn: conn, researcher: researcher, assignment_id: assignment_id} do
      view = open_participants(conn, researcher, assignment_id)

      view |> element(@add_button) |> render_click()
      close_dialog(view)
      refute has_element?(view, @dialog)

      view |> element(@add_button) |> render_click()

      assert has_element?(view, @dialog)
      assert length(reasons(view)) == 2
    end

    test "sees the one reason when only the Pay-in license is missing",
         %{conn: conn, admin: admin, institute: institute, researcher: researcher} = context do
      :ok = Org.Public.add_member(institute, researcher, admin)
      view = open_participants(conn, researcher, context.assignment_id)

      view |> element(@add_button) |> render_click()

      assert reasons(view) == [License.Reason.text({:no_license, :pay_in})]
    end

    test "sees the one reason when only the research institute is missing",
         %{conn: conn, admin: admin, researcher: researcher} = context do
      {:ok, _} = License.Public.grant(researcher, :pay_in, Date.add(Date.utc_today(), 30), admin)
      view = open_participants(conn, researcher, context.assignment_id)

      view |> element(@add_button) |> render_click()

      assert reasons(view) == [License.Reason.text(:no_research_institute)]
    end
  end

  describe "the check on confirm" do
    setup :give_grounds

    test "refuses a pay-in once the license is switched off while the form is open",
         %{conn: conn, researcher: researcher, assignment_id: assignment_id} = context do
      view = open_participants(conn, researcher, assignment_id)
      view |> element(@add_button) |> render_click()

      switch_off(context.license, context.admin)

      view |> form(@confirm_form, pay_in_request: @request) |> render_submit()
      render(view)

      assert has_element?(view, @dialog)
      assert reasons(view) == [License.Reason.text({:no_license, :pay_in})]
      refute has_element?(view, @confirm_form)
      assert [] = Repo.all(Fund.TransactionModel)
    end

    test "refuses a €0 pay-in once the member is removed while the form is open",
         %{conn: conn, researcher: researcher, assignment_id: assignment_id} = context do
      view = open_participants(conn, researcher, assignment_id)
      view |> element(@add_button) |> render_click()

      Org.Public.remove_member(context.institute, researcher, context.admin)

      view
      |> form(@confirm_form, pay_in_request: %{@request | "subject_reward" => "0"})
      |> render_submit()

      render(view)

      assert has_element?(view, @dialog)
      assert reasons(view) == [License.Reason.text(:no_research_institute)]
      assert [] = Repo.all(Fund.TransactionModel)
      assert %{info: %{subject_count: 0}} = assignment(assignment_id)
    end
  end

  describe "resuming a pending payment" do
    setup :give_grounds

    test "is refused with the reason once the license is switched off",
         %{conn: conn, researcher: researcher, assignment_id: assignment_id} = context do
      {:ok, _} =
        Fund.Public.create_pay_in(assignment(assignment_id), researcher, @request, %{
          license: context.license,
          membership: context.membership
        })

      switch_off(context.license, context.admin)
      view = open_participants(conn, researcher, assignment_id)

      view |> element(@resume_button) |> render_click()

      assert has_element?(view, @dialog)
      assert reasons(view) == [License.Reason.text({:no_license, :pay_in})]
    end
  end

  describe "a co-owner of the project" do
    setup :give_grounds

    test "is refused for themselves while the creator passes",
         %{conn: conn, researcher: researcher, project: project, assignment_id: assignment_id} do
      co_owner = Factories.insert!(:creator)
      Project.Public.add_owner!(project, co_owner)
      pool = Pool.Assembly.get_or_create_panl()

      assert {:ok, _} = License.Public.check(researcher, :pay_in, %{pool: pool})

      view = open_participants(conn, co_owner, assignment_id)
      view |> element(@add_button) |> render_click()

      assert reasons(view) == [
               License.Reason.text(:no_research_institute),
               License.Reason.text({:no_license, :pay_in}),
               License.Reason.text({:not_on_researcher_list, pool})
             ]

      refute has_element?(view, @confirm_form)
    end
  end

  describe "a study whose template targets a pool" do
    setup :give_grounds

    setup do
      %{pool: Pool.Assembly.get_or_create_panl()}
    end

    test "is refused for a researcher not on the pool's researcher list",
         %{conn: conn, researcher: researcher, assignment_id: assignment_id, pool: pool} = context do
      :ok = Pool.Public.remove_researcher(pool, researcher, context.admin)
      view = open_participants(conn, researcher, assignment_id)

      view |> element(@add_button) |> render_click()

      assert has_element?(view, @dialog)
      assert reasons(view) == [License.Reason.text({:not_on_researcher_list, pool})]
      refute has_element?(view, @confirm_form)
    end

    test "refuses the confirm once the researcher is removed from the list while the form is open",
         %{conn: conn, researcher: researcher, assignment_id: assignment_id, pool: pool} = context do
      view = open_participants(conn, researcher, assignment_id)
      view |> element(@add_button) |> render_click()
      refute has_element?(view, @dialog)

      :ok = Pool.Public.remove_researcher(pool, researcher, context.admin)
      view |> form(@confirm_form, pay_in_request: @request) |> render_submit()
      render(view)

      assert reasons(view) == [License.Reason.text({:not_on_researcher_list, pool})]
      assert [] = Repo.all(Fund.TransactionModel)
    end
  end

  # UC-LINK-03 A2: support changes the membership while the dialog is open; the
  # page runs the check again without a reload.
  describe "a membership that changes while the dialog is open" do
    test "the dialog closes once support adds the researcher to a research institute",
         %{conn: conn, admin: admin, institute: institute, researcher: researcher} = context do
      {:ok, _} = License.Public.grant(researcher, :pay_in, Date.add(Date.utc_today(), 30), admin)
      view = open_participants(conn, researcher, context.assignment_id)
      view |> element(@add_button) |> render_click()
      assert reasons(view) == [License.Reason.text(:no_research_institute)]

      :ok = Org.Public.add_member(institute, researcher, admin)

      refute has_element?(view, @dialog)
      view |> element(@add_button) |> render_click()
      assert has_element?(view, @confirm_form)
    end

    test "the dialog adds the membership once support removes the researcher from the institute",
         %{conn: conn, admin: admin, institute: institute, researcher: researcher} = context do
      give_grounds(context)
      pool = Pool.Assembly.get_or_create_panl()
      :ok = Pool.Public.remove_researcher(pool, researcher, admin)
      view = open_participants(conn, researcher, context.assignment_id)
      view |> element(@add_button) |> render_click()
      assert reasons(view) == [License.Reason.text({:not_on_researcher_list, pool})]

      Org.Public.remove_member(institute, researcher, admin)

      assert reasons(view) == [
               License.Reason.text(:no_research_institute),
               License.Reason.text({:not_on_researcher_list, pool})
             ]
    end
  end

  defp give_grounds(%{admin: admin, institute: institute, researcher: researcher}) do
    :ok = Org.Public.add_member(institute, researcher, admin)

    {:ok, license} =
      License.Public.grant(researcher, :pay_in, Date.add(Date.utc_today(), 30), admin)

    {:ok, %{membership: membership}} = License.Public.check(researcher, :pay_in, %{pool: nil})

    %{license: license, membership: membership}
  end

  defp open_participants(conn, user, assignment_id) do
    {:ok, conn: conn, user: _} = login(user, %{conn: conn})

    {:ok, view, _html} =
      conn
      |> put_connect_params(%{"viewport" => %{"width" => 1280, "height" => 800}})
      |> live(~m"/assignment/#{assignment_id}/content")

    view
  end

  defp reasons(view) do
    view
    |> render()
    |> Floki.parse_document!()
    |> Floki.find(@reason)
    |> Enum.map(&(&1 |> Floki.text() |> String.trim()))
  end

  defp close_dialog(view) do
    view
    |> element("[phx-click='close_modal'][phx-value-item^='license_refusal']")
    |> render_click()
  end

  defp switch_off(license, admin) do
    {:ok, _} = license |> License.Model.revoke_changeset(admin) |> Repo.update()
  end

  defp assert_recorded_grounds(%{license: %{id: license_id}, membership: %{id: membership_id}}) do
    assert [
             %Fund.TransactionModel{license_id: ^license_id, org_membership_id: ^membership_id} =
               t
           ] =
             Repo.all(Fund.TransactionModel)

    t
  end

  defp assignment(assignment_id) do
    Assignment.Public.get!(assignment_id, Assignment.Model.preload_graph(:down))
  end

  defp ensure_currency_ledger(currency) do
    case Fund.CurrencyLedgerModel.get_by_currency(currency) do
      nil -> Factories.insert!(:currency_ledger, %{currency: currency})
      existing -> existing
    end
  end
end
