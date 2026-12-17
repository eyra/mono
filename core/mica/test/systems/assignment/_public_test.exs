defmodule Systems.Assignment.PublicTest do
  use Mica.DataCase
  import Systems.Fund.TestHelper

  alias Systems.Account
  alias Systems.Assignment
  alias Systems.Crew
  alias Systems.Fund
  alias Systems.Monitor
  alias Systems.Fund

  alias Mica.Factories

  describe "assignment participations" do
    test "obtain_participation!/2 inserts a participation" do
      assignment = Factories.insert!(:assignment)
      %{user: user} = Factories.build(:affiliate_user) |> Repo.insert!()

      Assignment.Public.obtain_participation!(assignment, user)

      assert Assignment.Public.get_participation(assignment, user) != nil
    end

    test "obtain_participation!/2 is idempotent per (assignment, user)" do
      assignment = Factories.insert!(:assignment)
      %{user: user} = Factories.build(:affiliate_user) |> Repo.insert!()

      participation = Assignment.Public.obtain_participation!(assignment, user)
      participation_2 = Assignment.Public.obtain_participation!(assignment, user)

      assert participation.id == participation_2.id
    end

    test "get_participation/2 returns nil if no participation exists" do
      assignment = Factories.insert!(:assignment)
      %{user: user} = Factories.build(:affiliate_user) |> Repo.insert!()

      assert Assignment.Public.get_participation(assignment, user) == nil
    end

    test "get_participation/2 returns the participation if it exists" do
      assignment = Factories.insert!(:assignment)
      %{user: user} = Factories.build(:affiliate_user) |> Repo.insert!()

      %{id: participation_id} = Assignment.Public.obtain_participation!(assignment, user)

      assert %{id: ^participation_id} =
               Assignment.Public.get_participation(assignment, user)
    end

    test "list_participations/1 returns all participations" do
      assignment = Factories.insert!(:assignment)
      %{user: user} = Factories.build(:affiliate_user) |> Repo.insert!()
      %{user: user_2} = Factories.build(:affiliate_user) |> Repo.insert!()
      %{user: user_3} = Factories.build(:affiliate_user) |> Repo.insert!()

      %{id: id_1} = Assignment.Public.obtain_participation!(assignment, user)
      %{id: id_2} = Assignment.Public.obtain_participation!(assignment, user_2)
      %{id: id_3} = Assignment.Public.obtain_participation!(assignment, user_3)

      assert [
               %{id: ^id_1},
               %{id: ^id_2},
               %{id: ^id_3}
             ] = Assignment.Public.list_participations(assignment)
    end

    test "complete_participation/2 creates and completes when no participation exists" do
      assignment = Factories.insert!(:assignment)
      %{user: user} = Factories.build(:affiliate_user) |> Repo.insert!()

      assert {:ok, %{completed_at: %NaiveDateTime{}}} =
               Assignment.Public.complete_participation(assignment, user)
    end

    test "complete_participation/2 completes an existing incomplete participation" do
      assignment = Factories.insert!(:assignment)
      %{user: user} = Factories.build(:affiliate_user) |> Repo.insert!()

      %{id: participation_id, completed_at: nil} =
        Assignment.Public.obtain_participation!(assignment, user)

      assert {:ok, %{id: ^participation_id, completed_at: %NaiveDateTime{}}} =
               Assignment.Public.complete_participation(assignment, user)
    end

    test "complete_participation/2 is a no-op when participation is already completed" do
      assignment = Factories.insert!(:assignment)
      %{user: user} = Factories.build(:affiliate_user) |> Repo.insert!()

      {:ok, %{id: participation_id, completed_at: first_completed_at}} =
        Assignment.Public.complete_participation(assignment, user)

      {:ok, %{id: ^participation_id, completed_at: second_completed_at}} =
        Assignment.Public.complete_participation(assignment, user)

      assert first_completed_at == second_completed_at
    end
  end

  describe "assignments" do
    test "list_participants?/1 with 1 expired member" do
      user = %{id: user_id} = Factories.insert!(:member)

      crew_auth_node =
        Factories.build(:auth_node, %{
          role_assignments: [
            Factories.build(:participant, %{user: user})
          ]
        })

      crew = Factories.insert!(:crew, %{auth_node: crew_auth_node})

      assignment =
        Factories.insert!(:assignment, %{
          crew: crew,
          special: :data_donation,
          status: :online
        })

      %{id: member_id} = Crew.Factories.create_member(crew, user, %{expired: true})

      assert [
               %{user_id: ^user_id, member_id: ^member_id, public_id: 1, external_id: nil}
             ] = Assignment.Public.list_participants(assignment)
    end

    test "list_participants?/1 with 1 active member" do
      user = %{id: user_id} = Factories.insert!(:member)

      crew_auth_node =
        Factories.build(:auth_node, %{
          role_assignments: [
            Factories.build(:participant, %{user: user})
          ]
        })

      crew = Factories.insert!(:crew, %{auth_node: crew_auth_node})

      assignment =
        Factories.insert!(:assignment, %{
          crew: crew,
          special: :data_donation,
          status: :online
        })

      %{id: member_id} = Crew.Factories.create_member(crew, user)

      assert [
               %{user_id: ^user_id, member_id: ^member_id, public_id: 1, external_id: nil}
             ] = Assignment.Public.list_participants(assignment)
    end

    test "list_participants?/1 with 1 expired member and 1 active member" do
      user1 = %{id: user_1_id} = Factories.insert!(:member)
      user2 = %{id: user_2_id} = Factories.insert!(:member)

      crew_auth_node =
        Factories.build(:auth_node, %{
          role_assignments: [
            Factories.build(:participant, %{user: user1}),
            Factories.build(:participant, %{user: user2})
          ]
        })

      crew = Factories.insert!(:crew, %{auth_node: crew_auth_node})

      assignment =
        Factories.insert!(:assignment, %{
          crew: crew,
          special: :data_donation,
          status: :online
        })

      %{id: member_1_id} = Crew.Factories.create_member(crew, user1)
      %{id: member_2_id} = Crew.Factories.create_member(crew, user2)

      assert [
               %{user_id: ^user_1_id, member_id: ^member_1_id, public_id: 1, external_id: nil},
               %{user_id: ^user_2_id, member_id: ^member_2_id, public_id: 2, external_id: nil}
             ] = Assignment.Public.list_participants(assignment)
    end

    test "list_participants?/1 with 1 external user" do
      external_user =
        %{external_id: external_id, user: %{id: user_id}} = Factories.insert!(:external_user)

      crew_auth_node =
        Factories.build(:auth_node, %{
          role_assignments: [
            Factories.build(:participant, %{user: external_user.user})
          ]
        })

      crew = Factories.insert!(:crew, %{auth_node: crew_auth_node})

      assignment =
        Factories.insert!(:assignment, %{
          crew: crew,
          special: :data_donation,
          status: :online
        })

      %{id: member_id} = Crew.Factories.create_member(crew, external_user.user)

      assert [
               %{
                 user_id: ^user_id,
                 member_id: ^member_id,
                 public_id: 1,
                 external_id: ^external_id
               }
             ] = Assignment.Public.list_participants(assignment)
    end

    test "list_participants?/1 with 1 affiliate user" do
      affiliate = Factories.build(:affiliate) |> Repo.insert!()

      affiliate_user =
        %{identifier: identifier, user: %{id: user_id}} =
        Factories.insert!(:affiliate_user, %{identifier: "test", affiliate: affiliate})

      crew_auth_node =
        Factories.build(:auth_node, %{
          role_assignments: [
            Factories.build(:participant, %{user: affiliate_user.user})
          ]
        })

      crew = Factories.insert!(:crew, %{auth_node: crew_auth_node})

      assignment =
        Factories.insert!(:assignment, %{
          affiliate: affiliate,
          crew: crew,
          special: :data_donation,
          status: :online
        })

      %{id: member_id} = Crew.Factories.create_member(crew, affiliate_user.user)

      assert [
               %{user_id: ^user_id, member_id: ^member_id, public_id: 1, external_id: ^identifier}
             ] = Assignment.Public.list_participants(assignment)
    end

    test "list_participants?/1 with an affiliate lists every participant, by the id their data has" do
      with_panel_sign_in()
      assignment = Assignment.Factories.create_assignment_with_affiliate()
      [via_affiliate, imported, other] = for _ <- 1..3, do: Factories.insert!(:member)

      Enum.each(
        [via_affiliate, imported, other],
        &Assignment.Public.add_participant!(assignment, &1)
      )

      Assignment.Factories.add_affiliate_user(assignment, via_affiliate, "affiliate-1")

      # The panel's sub, kept only in the satellite, goes before the affiliate's identifier
      Assignment.Factories.add_affiliate_user(assignment, imported, "affiliate-2")
      Repo.insert!(%Systems.Account.Auth.Centerdata.UserModel{user: imported, sub: "panel-sub-1"})

      {:ok, other_public_id} = Assignment.Public.participant_id(assignment, other)

      assert [
               {via_affiliate.id, "affiliate-1"},
               {imported.id, "panel-sub-1"},
               {other.id, nil}
             ] ==
               assignment
               |> Assignment.Public.list_participants()
               |> Enum.map(&{&1.user_id, &1.external_id})

      # The upload files a participant's data under the id the export shows
      assert {:ok, "affiliate-1"} =
               Assignment.Public.participant_identifier(assignment, via_affiliate)

      assert {:ok, "panel-sub-1"} = Assignment.Public.participant_identifier(assignment, imported)
      assert {:ok, ^other_public_id} = Assignment.Public.participant_identifier(assignment, other)
    end

    test "has_open_spots?/1 true, with 1 expired member" do
      %{crew: crew} = assignment = Assignment.Factories.create_assignment(31, 1)

      user = Factories.insert!(:member)
      Crew.Factories.create_member(crew, user, %{expired: true})

      assert Assignment.Public.has_open_spots?(assignment)
    end

    test "has_open_spots?/1 true, with 1 expired member and 1 normal member" do
      %{crew: crew} = assignment = Assignment.Factories.create_assignment(31, 2)
      user1 = Factories.insert!(:member)
      user2 = Factories.insert!(:member)

      Crew.Factories.create_member(crew, user1, %{expired: true})
      Crew.Factories.create_member(crew, user2)

      assert Assignment.Public.has_open_spots?(assignment)
    end

    test "has_open_spots?/1 true, with 0 members" do
      assignment = Assignment.Factories.create_assignment(31, 1)

      assert Assignment.Public.has_open_spots?(assignment)
    end

    test "mark_expired_debug?/1 force=false, marked 1 expired task" do
      %{crew: crew} = assignment = Assignment.Factories.create_assignment(31, 1)

      user1 = Factories.insert!(:member)
      user2 = Factories.insert!(:member)
      user3 = Factories.insert!(:member)

      member1 = Crew.Factories.create_member(crew, user1)
      member2 = Crew.Factories.create_member(crew, user2)
      member3 = Crew.Factories.create_member(crew, user3)

      task1 = Crew.Factories.create_task(crew, member1, ["task1"])
      task2 = Crew.Factories.create_task(crew, member2, ["task2"], minutes_ago: 20)

      task3 =
        Crew.Factories.create_task(crew, member3, ["task3"], status: :completed, minutes_ago: 60)

      Assignment.Public.mark_expired_debug(assignment, false)

      assert is_nil(Crew.Public.get_member(crew, user1))
      assert %{expired: false} = Crew.Public.get_member(crew, user2)
      assert %{expired: false} = Crew.Public.get_member(crew, user3)

      assert %{expired: true} = Crew.Public.get_task!(task1.id)
      assert %{expired: false} = Crew.Public.get_task!(task2.id)
      assert %{expired: false} = Crew.Public.get_task!(task3.id)
    end

    test "mark_expired_debug?/1 force=true, marked all pending tasks" do
      %{crew: crew} = assignment = Assignment.Factories.create_assignment(31, 1)

      user1 = Factories.insert!(:member)
      user2 = Factories.insert!(:member)
      user3 = Factories.insert!(:member)

      member1 = Crew.Factories.create_member(crew, user1)
      member2 = Crew.Factories.create_member(crew, user2)
      member3 = Crew.Factories.create_member(crew, user3)

      task1 = Crew.Factories.create_task(crew, member1, ["task1"])
      task2 = Crew.Factories.create_task(crew, member2, ["task2"], minutes_ago: 20)

      task3 =
        Crew.Factories.create_task(crew, member3, ["task3"], status: :completed, minutes_ago: 60)

      Assignment.Public.mark_expired_debug(assignment, true)

      assert is_nil(Crew.Public.get_member(crew, user1))
      assert is_nil(Crew.Public.get_member(crew, user2))
      assert %{expired: false} = Crew.Public.get_member(crew, user3)

      assert %{expired: true} = Crew.Public.get_task!(task1.id)
      assert %{expired: true} = Crew.Public.get_task!(task2.id)
      assert %{expired: false} = Crew.Public.get_task!(task3.id)
    end

    test "apply_member/4 creates reward with deposit" do
      %{id: assignment_id, crew: crew, fund: %{id: fund_id}} =
        assignment = Assignment.Factories.create_assignment(31, 1)

      %{id: user_id} = user = Factories.insert!(:member)
      member = Crew.Factories.create_member(crew, user)

      task = Crew.Factories.create_task(crew, member, ["task1"])

      Assignment.Public.mark_expired_debug(assignment, false)

      assert is_nil(Crew.Public.get_member(crew, user))
      assert %{expired: true} = Crew.Public.get_task!(task.id)

      Assignment.Public.apply_member(assignment, user, ["task1"], 1000)

      idempotence_key = "assignment=#{assignment_id},user=#{user_id}"

      deposit_idempotence_key =
        "assignment=#{assignment_id},user=#{user_id},type=deposit,attempt=0"

      assert [
               %{
                 idempotence_key: ^idempotence_key,
                 amount: 1000,
                 attempt: 0,
                 user: %{id: ^user_id},
                 fund: %{id: ^fund_id},
                 deposit: %{idempotence_key: ^deposit_idempotence_key},
                 payment_id: nil
               }
             ] = Fund.Public.list_rewards(user, [:fund, :user, :deposit, :payment])
    end

    test "apply_member/4 re-uses expired member" do
      %{crew: crew} = assignment = Assignment.Factories.create_assignment(31, 1)
      user = Factories.insert!(:member)
      member = Crew.Factories.create_member(crew, user)
      task = Crew.Factories.create_task(crew, member, ["task1"])

      Assignment.Public.mark_expired_debug(assignment, false)

      assert is_nil(Crew.Public.get_member(crew, user))
      assert %{expired: true} = Crew.Public.get_task!(task.id)

      Assignment.Public.apply_member(assignment, user, ["task1"], 1000)

      assert %{expired: false} = Crew.Public.get_member(crew, user)
      assert %{expired: false} = Crew.Public.get_task!(task.id)
    end

    test "expire_member/2 does expire member and tasks and updates metric" do
      %{crew: crew} = assignment = Assignment.Factories.create_assignment(31, 1)
      user = Factories.insert!(:member)
      member = Crew.Factories.create_member(crew, user)
      task = Crew.Factories.create_task(crew, member, ["task1"])
      metric = ["assignment=#{assignment.id}", "topic=declined", "user=#{user.id}"]

      assert %{expired: false} = Crew.Public.get_member(crew, user)
      assert %{expired: false} = Crew.Public.get_task!(task.id)
      assert 0 = Monitor.Public.count(metric)

      Assignment.Public.expire_member(assignment, user)

      assert %{expired: true} = Crew.Public.get_member!(member.id)
      assert %{expired: true} = Crew.Public.get_task!(task.id)
      assert 1 = Monitor.Public.count(metric)
    end

    test "rollback_expired_deposits/0 resets reward" do
      user = Factories.insert!(:member)
      assignment = Assignment.Factories.create_assignment(31, 1)
      Assignment.Public.apply_member(assignment, user, ["task1"], 1000)
      Assignment.Public.mark_expired_debug(assignment, true)
      Assignment.Public.rollback_expired_deposits()

      assert [
               %{
                 amount: 1000,
                 attempt: 1,
                 deposit: nil,
                 payment: nil
               }
             ] = Fund.Public.list_rewards(user, [:deposit, :payment])

      assert %{
               available: %{balance_credit: 1000, balance_debit: 1000},
               pending: %{balance_credit: 1000, balance_debit: 1000}
             } = Fund.Public.get!(assignment.fund_id)
    end

    test "apply_member/3 re-apply member creates reward with next attempt deposit" do
      user = Factories.insert!(:member)
      assignment = Assignment.Factories.create_assignment(31, 1)
      Assignment.Public.apply_member(assignment, user, ["task1"], 1000)
      Assignment.Public.mark_expired_debug(assignment, true)
      Assignment.Public.rollback_expired_deposits()
      Assignment.Public.apply_member(assignment, user, ["task1"], 2000)

      deposit_idempotence_key =
        "assignment=#{assignment.id},user=#{user.id},type=deposit,attempt=1"

      assert [
               %{
                 amount: 2000,
                 attempt: 1,
                 deposit: %{idempotence_key: ^deposit_idempotence_key},
                 payment: nil
               }
             ] = Fund.Public.list_rewards(user, [:deposit, :payment])

      assert %{
               available: %{balance_credit: 1000, balance_debit: 3000},
               pending: %{balance_credit: 3000, balance_debit: 1000}
             } = Fund.Public.get!(assignment.fund_id)
    end

    test "approve_reward creates transaction from fund reserve to user wallet" do
      user = Factories.insert!(:member)
      assignment = Assignment.Factories.create_assignment(31, 1)
      Assignment.Public.apply_member(assignment, user, ["task1"], 1000)
      Assignment.Public.mark_expired_debug(assignment, true)
      Assignment.Public.rollback_expired_deposits()
      Assignment.Public.apply_member(assignment, user, ["task1"], 2000)
      {:ok, _} = approve_reward(Assignment.Private.reward_idempotence_key(assignment, user))

      deposit_idempotence_key =
        "assignment=#{assignment.id},user=#{user.id},type=deposit,attempt=1"

      payment_idempotence_key = "assignment=#{assignment.id},user=#{user.id},type=payment"

      assert [
               %{
                 amount: 2000,
                 attempt: 1,
                 deposit: %{idempotence_key: ^deposit_idempotence_key},
                 payment: %{idempotence_key: ^payment_idempotence_key}
               }
             ] = Fund.Public.list_rewards(user, [:deposit, :payment])

      assert %{
               available: %{balance_credit: 1000, balance_debit: 3000},
               pending: %{balance_credit: 3000, balance_debit: 3000}
             } = Fund.Public.get!(assignment.fund_id)
    end

    test "approve_reward is idempotent" do
      user = Factories.insert!(:member)
      assignment = Assignment.Factories.create_assignment(31, 1)
      Assignment.Public.apply_member(assignment, user, ["task1"], 1000)
      Assignment.Public.mark_expired_debug(assignment, true)
      Assignment.Public.rollback_expired_deposits()
      Assignment.Public.apply_member(assignment, user, ["task1"], 2000)
      idempotence_key = Assignment.Private.reward_idempotence_key(assignment, user)

      assert {:ok, %Fund.RewardModel{status: :approved}} = approve_reward(idempotence_key)
      assert {:ok, %Fund.RewardModel{status: :approved}} = approve_reward(idempotence_key)
    end

    test "rewarded_amount/2 after approve_reward" do
      user = Factories.insert!(:member)
      assignment = Assignment.Factories.create_assignment(31, 1)
      Assignment.Public.apply_member(assignment, user, ["task1"], 1000)
      Assignment.Public.mark_expired_debug(assignment, true)
      Assignment.Public.rollback_expired_deposits()
      Assignment.Public.apply_member(assignment, user, ["task1"], 2000)
      {:ok, _} = approve_reward(Assignment.Private.reward_idempotence_key(assignment, user))

      assert Assignment.Public.rewarded_amount(assignment, user) == 2000
    end

    test "rewarded_amount/2 before payout" do
      user = Factories.insert!(:member)
      assignment = Assignment.Factories.create_assignment(31, 1)
      Assignment.Public.apply_member(assignment, user, ["task1"], 1000)
      Assignment.Public.mark_expired_debug(assignment, true)
      Assignment.Public.rollback_expired_deposits()
      Assignment.Public.apply_member(assignment, user, ["task1"], 2000)

      assert Assignment.Public.rewarded_amount(assignment, user) == 0
    end

    test "open_spot_count/3 with 1 expired member" do
      %{crew: crew} = assignment = Assignment.Factories.create_assignment(10, 1)

      user = Factories.insert!(:member)
      Crew.Factories.create_member(crew, user, %{expired: true})

      assert Assignment.Public.open_spot_count(assignment) == 1
    end

    test "open_spot_count/3 with 1 expired and one open spot" do
      %{crew: crew} = assignment = Assignment.Factories.create_assignment(10, 2)
      user = Factories.insert!(:member)
      Crew.Factories.create_member(crew, user, %{expired: true})

      assert Assignment.Public.open_spot_count(assignment) == 2
    end

    test "open_spot_count/3 with all open spots" do
      assignment = Assignment.Factories.create_assignment(31, 3)
      assert Assignment.Public.open_spot_count(assignment) == 3
    end

    # Regression: FX#10029220671. A researcher adding themselves (or a colleague)
    # to a study as a non-participant crew member (e.g. tester/owner) must not
    # occupy one of the paid participant spots.
    test "open_spot_count/1 excludes non-participant crew members" do
      %{crew: crew} = assignment = Assignment.Factories.create_assignment(31, 2)

      tester = Factories.insert!(:member)
      Crew.Factories.create_member(crew, tester)

      participant = Factories.insert!(:member)
      Assignment.Public.add_participant!(assignment, participant)

      assert Assignment.Public.open_spot_count(assignment) == 1
    end

    test "exclude/2" do
      %{id: id1} = assignment1 = Assignment.Factories.create_assignment(31, 2)
      %{id: id2} = assignment2 = Assignment.Factories.create_assignment(31, 2)

      Assignment.Public.exclude(assignment1, assignment2)

      assert %{
               excluded: [%Systems.Assignment.Model{id: ^id2}]
             } = Assignment.Public.get!(assignment1.id, [:excluded])

      assert %{
               excluded: [%Systems.Assignment.Model{id: ^id1}]
             } = Assignment.Public.get!(assignment2.id, [:excluded])
    end

    test "include/2" do
      assignment1 = Assignment.Factories.create_assignment(31, 2)
      assignment2 = Assignment.Factories.create_assignment(31, 2)

      {:ok, _} = Assignment.Public.exclude(assignment1, assignment2)

      assignment1 = Assignment.Public.get!(assignment1.id, [:excluded])
      assignment2 = Assignment.Public.get!(assignment2.id, [:excluded])

      {:ok, _} = Assignment.Public.include(assignment1, assignment2)

      assert %{
               excluded: []
             } = Assignment.Public.get!(assignment1.id, [:excluded])

      assert %{
               excluded: []
             } = Assignment.Public.get!(assignment2.id, [:excluded])
    end

    test "excluded?/2 false: user has no task on excluded assignment" do
      assignment1 = Assignment.Factories.create_assignment(31, 2)
      assignment2 = Assignment.Factories.create_assignment(31, 2)

      user = Factories.insert!(:member)

      Assignment.Public.exclude(assignment1, assignment2)
      assert Assignment.Public.excluded?(assignment2, user) == false
    end

    test "excluded?/2 false: user has task on non-excluded assignment" do
      %{crew: crew1} = Assignment.Factories.create_assignment(31, 2)
      user = Factories.insert!(:member)
      member = Crew.Factories.create_member(crew1, user)

      assignment2 = Assignment.Factories.create_assignment(31, 2)

      Crew.Factories.create_task(crew1, member, ["task1"], minutes_ago: 10)
      assert Assignment.Public.excluded?(assignment2, user) == false
    end

    test "excluded?/2 true: user has task on excluded assignment" do
      %{crew: crew1} = assignment1 = Assignment.Factories.create_assignment(31, 2)
      assignment2 = Assignment.Factories.create_assignment(31, 2)

      user = Factories.insert!(:member)
      member = Crew.Factories.create_member(crew1, user)

      Crew.Factories.create_task(crew1, member, ["task1"], minutes_ago: 10)

      Assignment.Public.exclude(assignment1, assignment2)
      assert Assignment.Public.excluded?(assignment2, user) == true
    end

    test "excluded?/2 user has task on multiple excluded assignment" do
      %{crew: crew1} = assignment1 = Assignment.Factories.create_assignment(31, 2)
      user = Factories.insert!(:member)
      member = Crew.Factories.create_member(crew1, user)

      assignment2 = Assignment.Factories.create_assignment(31, 2)
      assignment3 = Assignment.Factories.create_assignment(31, 2)
      assignment4 = Assignment.Factories.create_assignment(31, 2)

      Crew.Factories.create_task(crew1, member, ["task1"], minutes_ago: 10)

      Assignment.Public.exclude(assignment1, assignment2)
      Assignment.Public.exclude(assignment1, assignment3)

      assert Assignment.Public.excluded?(assignment2, user) == true
      assert Assignment.Public.excluded?(assignment3, user) == true
      assert Assignment.Public.excluded?(assignment4, user) == false
    end

    test "excluded?/2 user has no task on multiple excluded assignment" do
      %{crew: crew1} = assignment1 = Assignment.Factories.create_assignment(31, 2)
      assignment2 = Assignment.Factories.create_assignment(31, 2)
      assignment3 = Assignment.Factories.create_assignment(31, 2)
      assignment4 = Assignment.Factories.create_assignment(31, 2)

      user = Factories.insert!(:member)
      member = Crew.Factories.create_member(crew1, user)

      Crew.Factories.create_task(crew1, member, ["task1"], minutes_ago: 10)

      Assignment.Public.exclude(assignment4, assignment2)
      Assignment.Public.exclude(assignment4, assignment3)

      assert Assignment.Public.excluded?(assignment1, user) == false
      assert Assignment.Public.excluded?(assignment2, user) == false
      assert Assignment.Public.excluded?(assignment3, user) == false
      assert Assignment.Public.excluded?(assignment4, user) == false
    end
  end

  describe "complete_participation/1" do
    setup {Systems.Assignment.TestHelper, :completable_participation}

    test "sets completed_at on the participation", %{participation: participation} do
      {:ok, updated} = Assignment.Public.complete_participation(participation)
      assert %NaiveDateTime{} = updated.completed_at
    end

    test "flips the reserved reward to :pending_approval via signal chain", %{
      participation: participation,
      idempotence_key: idempotence_key
    } do
      {:ok, _} = Assignment.Public.complete_participation(participation)

      assert %{status: :pending_approval} =
               Systems.Fund.Public.get_reward(idempotence_key, [])
    end

    test "is idempotent — second call is a no-op", %{
      participation: participation,
      idempotence_key: idempotence_key
    } do
      {:ok, once} = Assignment.Public.complete_participation(participation)
      {:ok, twice} = Assignment.Public.complete_participation(once)

      assert once.completed_at == twice.completed_at

      assert %{status: :pending_approval} =
               Systems.Fund.Public.get_reward(idempotence_key, [])
    end

    test "does not flip reward when the assignment has no fund" do
      unfunded = Factories.insert!(:assignment, %{fund: nil})
      user = Factories.insert!(:member)
      {:ok, participation} = Assignment.Public.obtain_participation(unfunded, user)

      assert {:ok, %{completed_at: %NaiveDateTime{}}} =
               Assignment.Public.complete_participation(participation)
    end
  end

  defp completed_participation_with_reward do
    user = Factories.insert!(:member)
    %{fund: fund} = assignment = Assignment.Factories.create_assignment(31, 1)

    assignment =
      Assignment.Public.get!(assignment.id, Assignment.Model.preload_graph(:down))

    idempotence_key = Assignment.Private.reward_idempotence_key(assignment, user)
    {:ok, _} = Systems.Fund.Public.create_reward(fund, 1000, user, idempotence_key)
    {:ok, _} = mark_pending_approval(idempotence_key)
    {:ok, participation} = Assignment.Public.obtain_participation(assignment, user)
    {:ok, participation} = Assignment.Public.complete_participation(participation)

    {:ok, participation: participation, idempotence_key: idempotence_key}
  end

  describe "accept_participation/1" do
    setup do
      completed_participation_with_reward()
    end

    test "sets accepted_at on the participation", %{participation: participation} do
      {:ok, updated} = Assignment.Public.accept_participation(participation)
      assert %NaiveDateTime{} = updated.accepted_at
    end

    test "flips reward to :approved and pays out via signal chain", %{
      participation: participation,
      idempotence_key: idempotence_key
    } do
      {:ok, _} = Assignment.Public.accept_participation(participation)

      assert %{status: :approved, payment_id: payment_id} =
               Systems.Fund.Public.get_reward(idempotence_key, [])

      refute is_nil(payment_id)
    end

    test "is idempotent — second call is a no-op", %{participation: participation} do
      {:ok, once} = Assignment.Public.accept_participation(participation)
      {:ok, twice} = Assignment.Public.accept_participation(once)

      assert once.accepted_at == twice.accepted_at
    end

    test "also accepts by id", %{
      participation: %{id: id},
      idempotence_key: idempotence_key
    } do
      {:ok, _} = Assignment.Public.accept_participation(id)

      assert %{status: :approved} =
               Systems.Fund.Public.get_reward(idempotence_key, [])
    end
  end

  describe "reject_participation/2" do
    setup do
      completed_participation_with_reward()
    end

    test "sets rejected_at and rejected_message on the participation", %{
      participation: participation
    } do
      {:ok, updated} = Assignment.Public.reject_participation(participation, "bad data")

      assert %NaiveDateTime{} = updated.rejected_at
      assert updated.rejected_message == "bad data"
    end

    test "flips reward to :rejected and rolls back the deposit via signal chain", %{
      participation: participation,
      idempotence_key: idempotence_key
    } do
      {:ok, _} = Assignment.Public.reject_participation(participation, "bad data")

      assert %{status: :rejected, deposit_id: nil} =
               Systems.Fund.Public.get_reward(idempotence_key, [])
    end

    test "reopens the assignment spot", %{participation: participation} do
      assignment = Assignment.Public.get!(participation.assignment_id, [:crew, :info])
      user = Account.Public.get_user!(participation.user_id)
      {:ok, _} = Assignment.Public.add_participant!(assignment, user)

      assignment = Assignment.Public.get!(participation.assignment_id, [:crew, :info])
      assert Assignment.Public.count_participants(assignment) == 1
      refute Assignment.Public.has_open_spots?(assignment)

      {:ok, _} = Assignment.Public.reject_participation(participation, "bad data")

      assignment = Assignment.Public.get!(participation.assignment_id, [:crew, :info])
      assert Assignment.Public.count_participants(assignment) == 0
      assert Assignment.Public.has_open_spots?(assignment)
    end

    test "is idempotent — second call is a no-op", %{participation: participation} do
      {:ok, once} = Assignment.Public.reject_participation(participation, "first reason")
      {:ok, twice} = Assignment.Public.reject_participation(once, "second reason (ignored)")

      assert once.rejected_at == twice.rejected_at
      assert once.rejected_message == twice.rejected_message
    end

    test "also rejects by id", %{
      participation: %{id: id},
      idempotence_key: idempotence_key
    } do
      {:ok, _} = Assignment.Public.reject_participation(id, "bad data")

      assert %{status: :rejected} =
               Systems.Fund.Public.get_reward(idempotence_key, [])
    end
  end

  describe "state transitions across accept/reject" do
    setup do
      completed_participation_with_reward()
    end

    test "accept after reject is blocked — spot has already reopened", %{
      participation: participation,
      idempotence_key: idempotence_key
    } do
      {:ok, rejected} = Assignment.Public.reject_participation(participation, "changed my mind")

      assert %{status: :rejected, deposit_id: nil} =
               Systems.Fund.Public.get_reward(idempotence_key, [])

      assert {:error, :participation_already_rejected} =
               Assignment.Public.accept_participation(rejected)

      # Participation stays rejected: no accepted_at written, reject state intact.
      reloaded = Mica.Repo.get!(Assignment.ParticipationModel, rejected.id)
      assert reloaded.accepted_at == nil
      assert %NaiveDateTime{} = reloaded.rejected_at

      # And the Fund reward stays rejected too — the Multi never ran.
      assert %{status: :rejected} = Systems.Fund.Public.get_reward(idempotence_key, [])
    end

    test "accept after reject is blocked when called by id", %{
      participation: %{id: id} = participation
    } do
      {:ok, _} = Assignment.Public.reject_participation(participation, "no")

      assert {:error, :participation_already_rejected} =
               Assignment.Public.accept_participation(id)
    end

    test "reject after accept is blocked — reward already paid out", %{
      participation: participation,
      idempotence_key: idempotence_key
    } do
      {:ok, accepted} = Assignment.Public.accept_participation(participation)

      assert %{status: :approved, payment_id: payment_id} =
               Systems.Fund.Public.get_reward(idempotence_key, [])

      refute is_nil(payment_id)

      assert {:error, :participation_already_accepted} =
               Assignment.Public.reject_participation(accepted, "too late")

      # Participation stays accepted: no rejected_at written, accept state intact.
      reloaded = Mica.Repo.get!(Assignment.ParticipationModel, accepted.id)
      assert %NaiveDateTime{} = reloaded.accepted_at
      assert reloaded.rejected_at == nil
      assert reloaded.rejected_message == nil

      # And the Fund reward stays approved — the Multi never ran.
      assert %{status: :approved, payment_id: ^payment_id} =
               Systems.Fund.Public.get_reward(idempotence_key, [])
    end

    test "reject after accept is blocked when called by id", %{
      participation: %{id: id} = participation
    } do
      {:ok, _} = Assignment.Public.accept_participation(participation)

      assert {:error, :participation_already_accepted} =
               Assignment.Public.reject_participation(id, "too late")
    end
  end

  describe "owners/1" do
    test "returns owners inherited from the top of the auth tree" do
      user = Factories.insert!(:member)
      assignment = Assignment.Factories.create_assignment(31, 1)
      :ok = Mica.Authorization.assign_role(user, assignment, :owner)

      assert [%{id: user_id}] = Assignment.Public.owners(assignment)
      assert user_id == user.id
    end

    test "returns [] when no one has :owner at any level" do
      assignment = Assignment.Factories.create_assignment(31, 1)
      assert [] = Assignment.Public.owners(assignment)
    end
  end

  describe "auto reward transition on task completion (guarded by required_tasks_finished_by?)" do
    setup do
      user = Factories.insert!(:member)
      %{fund: fund, crew: crew} = assignment = Assignment.Factories.create_assignment(31, 1)

      assignment = Assignment.Public.get!(assignment.id, Assignment.Model.preload_graph(:down))
      [%{tool_ref: tool_ref} = item_a] = assignment.workflow.items
      item_b = Assignment.Factories.create_workflow_item(assignment.workflow, tool_ref, "B", 1)

      member = Crew.Factories.create_member(crew, user)

      idempotence_key = Assignment.Private.reward_idempotence_key(assignment, user)
      {:ok, _} = Systems.Fund.Public.create_reward(fund, 1000, user, idempotence_key)

      [task_a, task_b] =
        for item <- [item_a, item_b] do
          identifier = Assignment.Private.task_identifier(assignment, item, member)
          Crew.Factories.create_task(crew, member, identifier)
        end

      {:ok, task_a: task_a, task_b: task_b, idempotence_key: idempotence_key}
    end

    test "reward stays :reserved after completing only one of two tasks", %{
      task_a: task_a,
      idempotence_key: idempotence_key
    } do
      {:ok, _} = Crew.Public.complete_task(task_a)

      assert %{status: :reserved} =
               Systems.Fund.Public.get_reward(idempotence_key, [])
    end

    test "reward flips to :pending_approval after completing the last task", %{
      task_a: task_a,
      task_b: task_b,
      idempotence_key: idempotence_key
    } do
      {:ok, _} = Crew.Public.complete_task(task_a)
      {:ok, _} = Crew.Public.complete_task(task_b)

      assert %{status: :pending_approval} =
               Systems.Fund.Public.get_reward(idempotence_key, [])
    end
  end

  describe "resetting an expired member after a task was deleted" do
    setup do
      user = Factories.insert!(:member)
      %{crew: crew} = assignment = Assignment.Factories.create_assignment_with_multiple_tasks()
      [deleted_item, kept_item] = Systems.Workflow.Model.ordered_items(assignment.workflow)

      {:ok, %{member: member}} = Assignment.Public.add_participant!(assignment, user)

      [deleted_task, kept_task] =
        for item <- [deleted_item, kept_item] do
          identifier = Assignment.Private.task_identifier(assignment, item, member)
          Crew.Public.create_task!(crew, [user], identifier)
        end

      non_item_task = Crew.Public.create_task!(crew, [user], ["task1"])

      {:ok, _} = Ecto.Multi.new() |> Crew.Public.expire_member(member) |> Repo.commit()
      Repo.delete!(deleted_item)

      {:ok,
       user: user,
       assignment: assignment,
       deleted_task: deleted_task,
       kept_task: kept_task,
       non_item_task: non_item_task}
    end

    test "reset_member/3 revives a task without an item id", %{
      user: user,
      assignment: assignment,
      non_item_task: non_item_task
    } do
      assert %{expired: true} = Repo.reload!(non_item_task)

      Assignment.Public.reset_member(assignment, user)

      assert %{expired: false} = Repo.reload!(non_item_task)
    end

    test "reset_member/3 keeps the deleted task expired", %{
      user: user,
      assignment: assignment,
      deleted_task: deleted_task
    } do
      Assignment.Public.reset_member(assignment, user)

      assert %{expired: true} = Repo.reload!(deleted_task)
    end

    test "reset_member/3 revives the remaining task", %{
      user: user,
      assignment: assignment,
      kept_task: kept_task
    } do
      Assignment.Public.reset_member(assignment, user)

      assert %{expired: false} = Repo.reload!(kept_task)
    end

    test "rejoining keeps the deleted task expired", %{
      user: user,
      assignment: assignment,
      deleted_task: deleted_task
    } do
      Assignment.Public.add_participant!(assignment, user)

      assert %{expired: true} = Repo.reload!(deleted_task)
    end
  end

  describe "ensure_tester/2" do
    setup do
      user = Factories.insert!(:member)
      assignment = Assignment.Factories.create_assignment_with_affiliate()

      {:ok, user: user, assignment: assignment}
    end

    test "makes the user a crew member with the tester role", %{
      user: user,
      assignment: assignment
    } do
      assert {:ok, _} = Assignment.Public.ensure_tester(assignment, user)

      assert Crew.Public.get_member(assignment.crew, user)
      assert Assignment.Public.tester?(assignment, user)
    end

    test "adds the tester role to an existing crew member", %{
      user: user,
      assignment: assignment
    } do
      Crew.Factories.create_member(assignment.crew, user)

      assert {:ok, _} = Assignment.Public.ensure_tester(assignment, user)

      assert Assignment.Public.tester?(assignment, user)
    end

    test "can be called again without adding rows", %{user: user, assignment: assignment} do
      assert {:ok, _} = Assignment.Public.ensure_tester(assignment, user)
      assert {:ok, _} = Assignment.Public.ensure_tester(assignment, user)

      assert [_] = Crew.Public.list_members(assignment.crew)
    end
  end

  describe "add_participant!/2 reserves reward at join" do
    setup do
      user = Factories.insert!(:member)
      assignment = Assignment.Factories.create_assignment(31, 1)

      assignment.info
      |> Ecto.Changeset.change(%{subject_reward: 100})
      |> Mica.Repo.update!()

      assignment =
        Assignment.Public.get!(assignment.id, Assignment.Model.preload_graph(:down))

      {:ok, user: user, assignment: assignment}
    end

    test "creates a :reserved reward with deposit", %{user: user, assignment: assignment} do
      Assignment.Public.add_participant!(assignment, user)

      idempotence_key = Assignment.Private.reward_idempotence_key(assignment, user)

      assert %{status: :reserved, amount: 100, deposit_id: deposit_id} =
               Fund.Public.get_reward(idempotence_key, [])

      refute is_nil(deposit_id)
    end

    test "Towel rollback returns money to fund.available and clears deposit", %{
      user: user,
      assignment: %{fund_id: fund_id, crew: crew} = assignment
    } do
      Assignment.Public.add_participant!(assignment, user)
      idempotence_key = Assignment.Private.reward_idempotence_key(assignment, user)
      original_available_after_join = Fund.Model.amount_available(Fund.Public.get!(fund_id))

      member = Crew.Public.get_member(crew, user)

      member
      |> Ecto.Changeset.change(%{
        expired: true,
        expire_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
      })
      |> Mica.Repo.update!()

      Assignment.Public.rollback_expired_deposits()

      assert %{deposit_id: nil} = Fund.Public.get_reward(idempotence_key, [])

      assert Fund.Model.amount_available(Fund.Public.get!(fund_id)) ==
               original_available_after_join + 100
    end

    test "is a no-op when subject_reward is 0", %{user: user, assignment: assignment} do
      assignment.info
      |> Ecto.Changeset.change(%{subject_reward: 0})
      |> Mica.Repo.update!()

      assignment =
        Assignment.Public.get!(assignment.id, Assignment.Model.preload_graph(:down))

      Assignment.Public.add_participant!(assignment, user)

      idempotence_key = Assignment.Private.reward_idempotence_key(assignment, user)
      assert nil == Fund.Public.get_reward(idempotence_key, [])
    end

    test "resolves currency for pre-fix fund (currency nil, ledger :EUR) without crashing", %{
      user: user,
      assignment: %{fund_id: fund_id} = assignment
    } do
      eur_ledger = Mica.Repo.insert!(Fund.CurrencyLedgerModel.create(:EUR))
      fund = Fund.Public.get!(fund_id)

      fund
      |> Ecto.Changeset.change(%{currency_id: nil, currency_ledger_id: eur_ledger.id})
      |> Mica.Repo.update!()

      # The resolved euro currency is :legal, which activates the fund balance
      # guard; give the fund enough available funds so the deposit succeeds.
      fund.available
      |> Ecto.Changeset.change(%{balance_credit: 10_000})
      |> Mica.Repo.update!()

      assignment =
        Assignment.Public.get!(assignment.id, Assignment.Model.preload_graph(:down))

      Assignment.Public.add_participant!(assignment, user)

      idempotence_key = Assignment.Private.reward_idempotence_key(assignment, user)

      assert %{status: :reserved, amount: 100, deposit_id: deposit_id} =
               Fund.Public.get_reward(idempotence_key, [])

      refute is_nil(deposit_id)
    end
  end

  describe "has_budget_capacity?/1" do
    setup do
      legal = Fund.Factories.create_currency("eur_capacity", :legal, "€", 2)
      virtual = Fund.Factories.create_currency("credits_capacity", :virtual, "c", 0)
      {:ok, legal: legal, virtual: virtual}
    end

    test "crashes on non-Assignment input" do
      assert_raise FunctionClauseError, fn ->
        apply(Assignment.Public, :has_budget_capacity?, [%{}])
      end
    end

    test "true when the legal fund covers the reward", %{legal: legal} do
      fund = Fund.Factories.create_fund("capacity_ok", legal)
      assignment = funded_assignment(fund, 100)

      assert Assignment.Public.has_budget_capacity?(assignment)
    end

    test "true at the exact boundary where available equals reward", %{legal: legal} do
      fund = Fund.Factories.create_fund("capacity_boundary", legal)
      assignment = funded_assignment(fund, 5000)

      assert Assignment.Public.has_budget_capacity?(assignment)
    end

    test "false when the legal fund cannot cover one more reward", %{legal: legal} do
      fund = Fund.Factories.create_fund("capacity_broke", legal)
      assignment = funded_assignment(fund, 6000)

      refute Assignment.Public.has_budget_capacity?(assignment)
    end

    test "true for a free assignment regardless of balance", %{legal: legal} do
      fund = Fund.Factories.create_fund("capacity_free", legal)
      assignment = funded_assignment(fund, 0)

      assert Assignment.Public.has_budget_capacity?(assignment)
    end

    test "true for a virtual currency even below the reward", %{virtual: virtual} do
      fund = Fund.Factories.create_fund("capacity_virtual", virtual)
      assignment = funded_assignment(fund, 6000)

      assert Assignment.Public.has_budget_capacity?(assignment)
    end

    # A paid assignment whose fund can't be resolved fails closed (treated as
    # full) and logs a warning via the budget_capacity/1 fallback. The warning
    # itself isn't asserted here because the test logger runs at :error.
    test "false for a paid assignment without a fund" do
      refute Assignment.Public.has_budget_capacity?(funded_assignment(nil, 6000))
    end
  end

  describe "owner!/1" do
    test "finds an owner assigned on the top of the tree" do
      %{id: user_id} = user = Factories.insert!(:creator)
      top = Mica.Authorization.create_node!()
      assignment = assignment_under(Mica.Authorization.create_node!(top))

      :ok = assign_owner(user, top)

      assert %{id: ^user_id} = Assignment.Public.owner!(assignment)
    end

    # The reason for using users_with_inherited_role/3 over a walk to the top
    # entity: an owner assigned halfway up the tree is a real configuration and
    # asking only the top node would miss it.
    test "finds an owner assigned on an intermediate node" do
      %{id: user_id} = user = Factories.insert!(:creator)
      middle = Mica.Authorization.create_node!(Mica.Authorization.create_node!())
      assignment = assignment_under(Mica.Authorization.create_node!(middle))

      :ok = assign_owner(user, middle)

      assert %{id: ^user_id} = Assignment.Public.owner!(assignment)
    end

    test "finds an owner assigned directly on the assignment" do
      %{id: user_id} = user = Factories.insert!(:creator)
      node = Mica.Authorization.create_node!(Mica.Authorization.create_node!())
      assignment = assignment_under(node)

      :ok = assign_owner(user, node)

      assert %{id: ^user_id} = Assignment.Public.owner!(assignment)
    end

    test "ignores a role that is not :owner" do
      user = Factories.insert!(:creator)
      top = Mica.Authorization.create_node!()
      assignment = assignment_under(Mica.Authorization.create_node!(top))

      :ok = Mica.Authorization.assign_role(user, node_id(top), :participant)

      assert Assignment.Public.owner!(assignment) == nil
    end

    test "does not pick up an owner from a sibling tree" do
      user = Factories.insert!(:creator)
      assignment = assignment_under(Mica.Authorization.create_node!())

      :ok = assign_owner(user, Mica.Authorization.create_node!())

      assert Assignment.Public.owner!(assignment) == nil
    end

    test "returns nil when the tree carries no owner" do
      assignment = assignment_under(Mica.Authorization.create_node!())

      assert Assignment.Public.owner!(assignment) == nil
    end
  end

  defp assignment_under(%Mica.Authorization.Node{id: parent_id}) do
    auth_node = Factories.insert!(:auth_node, %{parent_id: parent_id})
    Factories.insert!(:assignment, %{auth_node: auth_node})
  end

  # assign_role/3 resolves its target through the AuthorizationNode protocol,
  # which a raw Node struct does not implement — it takes the id.
  defp assign_owner(user, node), do: Mica.Authorization.assign_role(user, node_id(node), :owner)

  defp node_id(%Mica.Authorization.Node{id: id}), do: id

  defp funded_assignment(fund, subject_reward) do
    info =
      Factories.insert!(:assignment_info, %{
        subject_count: 1,
        subject_reward: subject_reward,
        duration: "31",
        language: :en,
        devices: [:desktop]
      })

    Factories.insert!(:assignment, %{info: info, fund: fund})
  end

  describe "participant_identifier/2" do
    test "returns the member's identifier at the assignment's affiliate" do
      assignment = Assignment.Factories.create_assignment_with_affiliate()
      user = Factories.insert!(:member)
      Assignment.Public.add_participant!(assignment, user)
      Assignment.Factories.add_affiliate_user(assignment, user, "panel-42")

      assert {:ok, "panel-42"} = Assignment.Public.participant_identifier(assignment, user)
    end

    test "returns the member id for a member without an identifier at the affiliate" do
      assignment = Assignment.Factories.create_assignment_with_affiliate()
      user = Factories.insert!(:member)
      Assignment.Public.add_participant!(assignment, user)
      {:ok, public_id} = Assignment.Public.participant_id(assignment, user)

      assert {:ok, ^public_id} = Assignment.Public.participant_identifier(assignment, user)
    end

    test "ignores the member's identifier at another affiliate" do
      assignment = Assignment.Factories.create_assignment_with_affiliate()
      other_study = Assignment.Factories.create_assignment_with_affiliate()
      user = Factories.insert!(:member)
      Assignment.Public.add_participant!(assignment, user)
      Assignment.Factories.add_affiliate_user(other_study, user, "panel-other")
      {:ok, public_id} = Assignment.Public.participant_id(assignment, user)

      assert {:ok, ^public_id} = Assignment.Public.participant_identifier(assignment, user)
    end

    test "returns the member id for an assignment without an affiliate" do
      assignment =
        Assignment.Factories.create_assignment(31, 0, :online)
        |> Repo.preload(Assignment.Model.preload_graph(:down))

      user = Factories.insert!(:member)
      Assignment.Public.add_participant!(assignment, user)
      {:ok, public_id} = Assignment.Public.participant_id(assignment, user)

      assert {:ok, ^public_id} = Assignment.Public.participant_identifier(assignment, user)
    end

    test "returns :error for a user who is not a member" do
      assignment = Assignment.Factories.create_assignment_with_affiliate()
      user = Factories.insert!(:member)
      Assignment.Factories.add_affiliate_user(assignment, user, "panel-43")

      assert :error = Assignment.Public.participant_identifier(assignment, user)
    end
  end

  # Centerdata as the panel's sign-in, whose satellite keeps a member's sub
  defp with_panel_sign_in do
    account = Application.get_env(:mica, :account)

    on_exit(fn ->
      if account,
        do: Application.put_env(:mica, :account, account),
        else: Application.delete_env(:mica, :account)
    end)

    Application.put_env(:mica, :account,
      auth_methods: %{centerdata: %{satellite: true, provider: %{expose_sub: true}}}
    )
  end
end
