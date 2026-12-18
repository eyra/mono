defmodule MicaSaasWeb.Features.ApproveParticipationTest do
  @moduledoc """
  Researcher's Contributions-tab happy paths: a completed contribution
  shows up in the Pending section; clicking "Confirm all" drains it, and
  declining it with a reason mails the participant.

  The reward is reserved through `Fund.Public` and the participation is
  completed through the real `Assignment.Public.complete_participation/1`,
  so the participation Multi + Switch signal chain that create the Pending
  row + PendingContributions NA are actually exercised. If either link
  breaks, the pending row wouldn't appear here and the assertion would fail.
  """

  use MicaSaasWeb.FeatureCase

  alias Systems.Assignment
  alias Systems.Crew
  alias Systems.Fund
  alias Systems.Project

  setup do
    Factories.insert!(:currency_ledger, %{currency: :EUR})
    :ok
  end

  @tag :feature
  feature "researcher confirms a pending contribution from the Contributions tab",
          %{session: session} do
    %{researcher: researcher, password: password, assignment: assignment, participation_id: id} =
      pending_contribution()

    session
    |> open_contributions(researcher, password, assignment)
    |> assert_has(Query.css("[data-testid='pending-row-#{id}']"))
    |> click(Query.css("[data-testid='confirm-all-button']"))
    |> assert_has(Query.css("[data-testid='contributions-pending-empty']"))
    |> assert_has(Query.css("[data-testid='contributions-confirmed-row-#{id}']"))
  end

  @tag :feature
  feature "researcher declines a pending contribution and the participant gets a mail",
          %{session: session} do
    # The mail is sent from the LiveView process; send it to the test instead.
    # Global setting: this module must stay sync (FeatureCase is not async).
    Application.put_env(:bamboo, :shared_test_process, self())
    on_exit(fn -> Application.delete_env(:bamboo, :shared_test_process) end)

    %{
      researcher: researcher,
      password: password,
      assignment: assignment,
      participant: participant,
      participation_id: id
    } = pending_contribution()

    session = open_contributions(session, researcher, password, assignment)

    # The researcher retypes the row's label, such as "Participant 1", to confirm.
    subject_label =
      Wallaby.Browser.text(session, Query.css("[data-testid='pending-row-#{id}'] td", at: 0))

    session
    |> click(Query.css("[data-testid='decline-#{id}']"))
    |> assert_has(Query.css("[data-testid='decline-contribution-form']"))
    |> fill_in(Query.css("textarea[name='decline[reason]']"), with: "The answers were empty")
    |> fill_in(Query.css("input[name='decline[confirm_input]']"), with: subject_label)
    |> click(Query.css("[data-testid='decline-submit-button']"))
    |> assert_has(Query.css("[data-testid='contributions-pending-empty']"))
    |> assert_has(Query.css("[data-testid='contributions-declined']"))

    email = participant.email

    assert_receive {:delivered_email,
                    %Bamboo.Email{
                      to: [{_, ^email}],
                      subject: "Your contribution was declined",
                      text_body: text
                    }},
                   5_000

    assert text =~ "The answers were empty"
  end

  defp open_contributions(session, researcher, password, assignment) do
    session
    |> visit("/user/signin?tab=creator")
    |> fill_in(Query.css("[data-testid='signin-email-input']"), with: researcher.email)
    |> fill_in(Query.css("[data-testid='signin-password-input']"), with: password)
    |> click(Query.css("[data-testid='signin-submit-button']"))
    |> assert_path_changed_from("/user/signin")
    |> visit("/assignment/#{assignment.id}/content?tab=contributions")
    |> assert_has(Query.css("[data-testid='contributions-view']"))
  end

  defp pending_contribution do
    password = Factories.valid_user_password()

    researcher =
      Factories.insert!(:member, %{
        password: password,
        confirmed_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second),
        creator: true
      })

    participant =
      Factories.insert!(:member, %{
        confirmed_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second),
        creator: false
      })

    # Assignment via the questionnaire factory (gives us crew + workflow +
    # workflow_item). Wrapped in project_item + project_node + project so
    # the LV's Project.LiveHook resolves a `branch` (otherwise
    # ContentPageBuilder.view_model/2 crashes calling `Concept.Branch.hierarchy(nil)`).
    assignment = Assignment.Factories.create_questionnaire_assignment()

    assignment
    |> Project.Factories.build_item()
    |> Project.Factories.build_node()
    |> Project.Factories.build_project()
    |> Mica.Repo.insert!()

    currency = Factories.insert!(:currency, %{name: "eur_test"})

    fund =
      Factories.insert!(:fund, %{
        name: "fund_#{assignment.id}",
        currency: currency
      })

    {:ok, _} =
      assignment
      |> Assignment.Model.changeset(fund)
      |> Mica.Repo.update()

    assignment =
      Mica.Repo.get!(Assignment.Model, assignment.id)
      |> Mica.Repo.preload(Assignment.Model.preload_graph(:down), force: true)

    # Researcher owns the assignment so they can see the Contributions tab.
    Factories.insert!(:role_assignment, %{
      node: assignment.auth_node,
      role: :owner,
      principal_id: researcher.id
    })

    [workflow_item | _] = assignment.workflow.items

    member = Crew.Factories.create_member(assignment.crew, participant)
    identifier = ["item=#{workflow_item.id}", "member=#{member.id}"]
    Crew.Factories.create_task(assignment.crew, member, identifier, status: :completed)

    # A reward reserved through the Fund, so declining can give it back.
    idempotence_key = Assignment.Private.reward_idempotence_key(assignment, participant)
    {:ok, _} = Fund.Public.create_reward(fund, 1000, participant, idempotence_key)
    {:ok, _} = Fund.TestHelper.mark_pending_approval(idempotence_key)

    {:ok, participation} = Assignment.Public.obtain_participation(assignment, participant)
    {:ok, %{id: participation_id}} = Assignment.Public.complete_participation(participation)

    %{
      researcher: researcher,
      password: password,
      participant: participant,
      assignment: assignment,
      participation_id: participation_id
    }
  end
end
