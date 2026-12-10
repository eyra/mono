defmodule MicaSaas.Systems.Org.PublicTest do
  use Mica.DataCase

  alias Mica.Factories
  alias Systems.Org
  alias Systems.Org.Public

  describe "owner management" do
    alias Systems.NextAction

    test "assign_owner/2 creates AddDomainMembers NextAction when domain-matched users exist" do
      domain = "assign-owner-match.test"

      org =
        Factories.insert!(:org_node, %{
          identifier: ["assign_owner_match_org"],
          domains: [domain]
        })

      _candidate = Factories.insert!(:member, %{email: "candidate@#{domain}"})
      owner = Factories.insert!(:member)

      :ok = Public.assign_owner(org, owner)

      next_actions =
        NextAction.Public.list_next_actions_by_type(owner, Org.NextActions.AddDomainMembers)

      assert next_actions != []
    end

    test "revoke_owner/2 clears the AddDomainMembers NextAction for the revoked owner" do
      domain = "revoke-clear.test"

      org =
        Factories.insert!(:org_node, %{
          identifier: ["revoke_clear_org"],
          domains: [domain]
        })

      _candidate = Factories.insert!(:member, %{email: "candidate@#{domain}"})
      owner = Factories.insert!(:member)

      :ok = Public.assign_owner(org, owner)

      assert [_ | _] =
               NextAction.Public.list_next_actions_by_type(
                 owner,
                 Org.NextActions.AddDomainMembers
               )

      :ok = Public.revoke_owner(org, owner)

      assert Enum.empty?(
               NextAction.Public.list_next_actions_by_type(
                 owner,
                 Org.NextActions.AddDomainMembers
               )
             )
    end

    test "revoke_owner/2 leaves other owners' NextActions intact" do
      domain = "revoke-isolation.test"

      org =
        Factories.insert!(:org_node, %{
          identifier: ["revoke_isolation_org"],
          domains: [domain]
        })

      _candidate = Factories.insert!(:member, %{email: "candidate@#{domain}"})
      owner1 = Factories.insert!(:member)
      owner2 = Factories.insert!(:member)

      :ok = Public.assign_owner(org, owner1)
      :ok = Public.assign_owner(org, owner2)

      assert [_ | _] =
               NextAction.Public.list_next_actions_by_type(
                 owner1,
                 Org.NextActions.AddDomainMembers
               )

      assert [_ | _] =
               NextAction.Public.list_next_actions_by_type(
                 owner2,
                 Org.NextActions.AddDomainMembers
               )

      :ok = Public.revoke_owner(org, owner1)

      assert Enum.empty?(
               NextAction.Public.list_next_actions_by_type(
                 owner1,
                 Org.NextActions.AddDomainMembers
               )
             )

      assert [_ | _] =
               NextAction.Public.list_next_actions_by_type(
                 owner2,
                 Org.NextActions.AddDomainMembers
               )
    end
  end

  describe "sync_next_actions_for_new_user/1" do
    alias Systems.NextAction

    test "creates NextAction for org owner when new user's domain matches" do
      # Create an org with a unique domain
      org =
        Factories.insert!(:org_node, %{
          identifier: ["sync_test_org"],
          domains: ["sync-test.example"]
        })

      # Create an owner for the org
      owner = Factories.insert!(:member)
      Mica.Authorization.assign_role(owner, org, :owner)

      # Create a new user with matching domain
      new_user = Factories.insert!(:member, %{email: "newuser@sync-test.example"})

      # Sync next actions for the new user
      Public.sync_next_actions_for_new_user(new_user)

      # Verify the owner has a NextAction of the correct type
      next_actions =
        NextAction.Public.list_next_actions_by_type(owner, Org.NextActions.AddDomainMembers)

      assert next_actions != []
    end

    test "creates NextAction for multiple org owners" do
      # Create an org with a unique domain
      org =
        Factories.insert!(:org_node, %{
          identifier: ["multi_owner_org"],
          domains: ["multi-owner.test"]
        })

      # Create two owners for the org
      owner1 = Factories.insert!(:member)
      owner2 = Factories.insert!(:member)
      Mica.Authorization.assign_role(owner1, org, :owner)
      Mica.Authorization.assign_role(owner2, org, :owner)

      # Create a new user with matching domain
      new_user = Factories.insert!(:member, %{email: "newuser@multi-owner.test"})

      # Sync next actions for the new user
      Public.sync_next_actions_for_new_user(new_user)

      # Verify both owners have a NextAction
      next_actions1 =
        NextAction.Public.list_next_actions_by_type(owner1, Org.NextActions.AddDomainMembers)

      next_actions2 =
        NextAction.Public.list_next_actions_by_type(owner2, Org.NextActions.AddDomainMembers)

      assert next_actions1 != []
      assert next_actions2 != []
    end
  end

  # Regression coverage for FX#10587023835: an archived organisation kept
  # showing its "New members available" banner on Admin → Organisations.
  describe "AddDomainMembers NextAction of archived organisations" do
    alias Systems.NextAction

    defp domain_member_actions(user),
      do: NextAction.Public.list_next_actions_by_type(user, Org.NextActions.AddDomainMembers)

    defp full_node(org), do: Public.get_node!(org.id, Org.NodeModel.preload_graph(:full))

    test "archive/1 clears it for everyone who has it, and only for that organisation" do
      org = Factories.insert!(:org_node, %{identifier: ["archived"], domains: ["archived.test"]})
      other = Factories.insert!(:org_node, %{identifier: ["active"], domains: ["active.test"]})
      _candidate = Factories.insert!(:member, %{email: "candidate@archived.test"})
      _other_candidate = Factories.insert!(:member, %{email: "candidate@active.test"})

      owner = Factories.insert!(:member)
      :ok = Public.assign_owner(org, owner)

      # As the admin page does for system admins (sync_all_domain_match_next_actions/1).
      admin = Factories.insert!(:member)
      Public.sync_domain_match_next_action(full_node(org), admin)
      Public.sync_domain_match_next_action(full_node(other), admin)

      assert [_] = domain_member_actions(owner)
      assert [_, _] = domain_member_actions(admin)

      {:ok, _} = Public.archive(org)

      assert [] = domain_member_actions(owner)
      assert [%{action_type: Org.NextActions.AddDomainMembers}] = domain_member_actions(admin)
    end

    test "restore/1 brings the owners' one back only when domain-matched users exist" do
      matched =
        Factories.insert!(:org_node, %{identifier: ["matched"], domains: ["matched.test"]})

      empty = Factories.insert!(:org_node, %{identifier: ["empty"], domains: ["empty.test"]})
      _candidate = Factories.insert!(:member, %{email: "candidate@matched.test"})
      joined = Factories.insert!(:member, %{email: "joined@empty.test"})

      matched_owner = Factories.insert!(:member)
      empty_owner = Factories.insert!(:member)
      :ok = Public.assign_owner(matched, matched_owner)
      :ok = Public.assign_owner(empty, empty_owner)
      assert [_] = domain_member_actions(empty_owner)

      {:ok, matched} = Public.archive(matched)
      {:ok, empty} = Public.archive(empty)
      assert [] = domain_member_actions(matched_owner)

      # While archived, the only domain-matched user of `empty` becomes a member.
      :ok = Public.add_member(empty, joined)

      {:ok, _} = Public.restore(matched)
      {:ok, _} = Public.restore(empty)

      assert [_] = domain_member_actions(matched_owner)
      assert [] = domain_member_actions(empty_owner)
    end

    test "sync_domain_match_next_action/3 doesn't create it for an organisation archived since it was loaded" do
      org =
        Factories.insert!(:org_node, %{identifier: ["stale_sync"], domains: ["stale-sync.test"]})

      _candidate = Factories.insert!(:member, %{email: "candidate@stale-sync.test"})
      user = Factories.insert!(:member)

      # As loaded by a Members tab that was open when the organisation was archived.
      stale = full_node(org)
      {:ok, _} = Public.archive(org)

      Public.sync_domain_match_next_action(stale, user)

      assert [] = domain_member_actions(user)
    end
  end
end
