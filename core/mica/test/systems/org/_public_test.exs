defmodule Systems.Org.PublicTest do
  use Mica.DataCase

  import Frameworks.Signal.TestHelper

  alias Mica.Factories
  alias Systems.Org
  alias Systems.Org.Public

  describe "organisation" do
    test "create minimal node" do
      assert %{identifier: ["uva"]} = Public.create_node!(%{identifier: ["uva"]})
    end

    test "create existing node fails" do
      Public.create_node!(%{identifier: ["uva"]})

      assert_raise Ecto.InvalidChangesetError, fn ->
        Public.create_node!(%{identifier: ["uva"]})
      end
    end

    test "get_node/2 returns node by identifier" do
      org = Factories.insert!(:org_node, %{identifier: ["test_get"]})

      result = Public.get_node(["test_get"])
      assert result.id == org.id
    end

    test "get_node/2 returns nil for non-existent identifier" do
      assert Public.get_node(["non_existent"]) == nil
    end

    test "get_link/3 returns link between two nodes" do
      node1 = Public.create_node!(%{identifier: ["link_from"]})
      node2 = Public.create_node!(%{identifier: ["link_to"]})
      Public.create_link!(node1, node2)

      link = Public.get_link(node1, node2)

      assert link.from_id == node1.id
      assert link.to_id == node2.id
    end

    test "get_link/3 returns nil when no link exists" do
      node1 = Public.create_node!(%{identifier: ["no_link_1"]})
      node2 = Public.create_node!(%{identifier: ["no_link_2"]})

      assert Public.get_link(node1, node2) == nil
    end

    test "link two nodes unidirectional" do
      %{id: node1_id} = node1 = Public.create_node!(%{identifier: ["uva"]})
      %{id: node2_id} = node2 = Public.create_node!(%{identifier: ["sbe"]})

      assert %{
               from: %{id: ^node1_id},
               to: %{id: ^node2_id}
             } = Public.create_link!(node1, node2)

      assert %{
               links: [
                 %{
                   id: ^node2_id
                 }
               ],
               reverse_links: []
             } = Public.get_node!(node1_id, [:links, :reverse_links])

      assert %{
               links: [],
               reverse_links: [
                 %{
                   id: ^node1_id
                 }
               ]
             } = Public.get_node!(node2_id, [:links, :reverse_links])
    end

    test "link two nodes bidirectional" do
      %{id: node1_id} = node1 = Public.create_node!(%{identifier: ["uva"]})
      %{id: node2_id} = node2 = Public.create_node!(%{identifier: ["sbe"]})

      Public.create_link!(node1, node2)
      Public.create_link!(node2, node1)

      assert %{
               links: [
                 %{
                   id: ^node2_id
                 }
               ],
               reverse_links: [
                 %{
                   id: ^node2_id
                 }
               ]
             } = Public.get_node!(node1_id, [:links, :reverse_links])

      assert %{
               links: [
                 %{
                   id: ^node1_id
                 }
               ],
               reverse_links: [
                 %{
                   id: ^node1_id
                 }
               ]
             } = Public.get_node!(node2_id, [:links, :reverse_links])
    end
  end

  describe "user association management" do
    test "add_user/2 with identifier adds user to org" do
      org = Factories.insert!(:org_node, %{identifier: ["add_user_org"]})
      user = Factories.insert!(:member)

      Public.add_user(["add_user_org"], user)

      org_with_users = Public.get_node!(org.id, [:users])
      assert length(org_with_users.users) == 1
      assert hd(org_with_users.users).id == user.id
    end

    test "add_user/2 with node adds user to org" do
      org = Factories.insert!(:org_node, %{identifier: ["add_user_node"]})
      user = Factories.insert!(:member)

      Public.add_user(org, user)

      org_with_users = Public.get_node!(org.id, [:users])
      assert length(org_with_users.users) == 1
      assert hd(org_with_users.users).id == user.id
    end

    test "add_user/2 handles duplicate gracefully" do
      org = Factories.insert!(:org_node, %{identifier: ["dup_user_org"]})
      user = Factories.insert!(:member)

      Public.add_user(org, user)
      Public.add_user(org, user)

      org_with_users = Public.get_node!(org.id, [:users])
      assert length(org_with_users.users) == 1
    end

    test "delete_user/2 with identifier removes user from org" do
      org = Factories.insert!(:org_node, %{identifier: ["del_user_org"]})
      user = Factories.insert!(:member)
      Public.add_user(org, user)

      Public.delete_user(["del_user_org"], user)

      org_with_users = Public.get_node!(org.id, [:users])
      assert Enum.empty?(org_with_users.users)
    end

    test "delete_user/2 with node removes user from org" do
      org = Factories.insert!(:org_node, %{identifier: ["del_node_org"]})
      user = Factories.insert!(:member)
      Public.add_user(org, user)

      Public.delete_user(org, user)

      org_with_users = Public.get_node!(org.id, [:users])
      assert Enum.empty?(org_with_users.users)
    end
  end

  describe "node listing" do
    test "list_nodes/1 returns all non-archived nodes" do
      org1 = Factories.insert!(:org_node, %{identifier: ["list_org1"]})
      org2 = Factories.insert!(:org_node, %{identifier: ["list_org2"]})

      archived_org =
        Factories.insert!(:org_node, %{
          identifier: ["list_archived"],
          archived_at: DateTime.utc_now() |> DateTime.truncate(:second)
        })

      nodes = Public.list_nodes([])
      node_ids = Enum.map(nodes, & &1.id)

      assert org1.id in node_ids
      assert org2.id in node_ids
      refute archived_org.id in node_ids
    end

    test "list_nodes/2 with user returns orgs the user belongs to" do
      user = Factories.insert!(:member)
      org1 = Factories.insert!(:org_node, %{identifier: ["user_org1"]})
      org2 = Factories.insert!(:org_node, %{identifier: ["user_org2"]})
      _org3 = Factories.insert!(:org_node, %{identifier: ["other_org"]})

      Public.add_user(org1, user)
      Public.add_user(org2, user)

      nodes = Public.list_nodes(user, [])
      node_ids = Enum.map(nodes, & &1.id)

      assert length(nodes) == 2
      assert org1.id in node_ids
      assert org2.id in node_ids
    end

    test "list_nodes/2 with identifier_template returns matching nodes" do
      _org1 = Factories.insert!(:org_node, %{identifier: ["parent", "child1"]})
      _org2 = Factories.insert!(:org_node, %{identifier: ["parent", "child2"]})
      _other = Factories.insert!(:org_node, %{identifier: ["other"]})

      nodes = Public.list_nodes(["parent"], [])

      assert length(nodes) == 2
      identifiers = Enum.map(nodes, & &1.identifier)
      assert ["parent", "child1"] in identifiers
      assert ["parent", "child2"] in identifiers
    end

    test "list_all_nodes/1 includes archived nodes" do
      org = Factories.insert!(:org_node, %{identifier: ["all_org"]})

      archived_org =
        Factories.insert!(:org_node, %{
          identifier: ["all_archived"],
          archived_at: DateTime.utc_now() |> DateTime.truncate(:second)
        })

      nodes = Public.list_all_nodes([])
      node_ids = Enum.map(nodes, & &1.id)

      assert org.id in node_ids
      assert archived_org.id in node_ids
    end

    test "list_archived_nodes/1 returns only archived nodes" do
      org = Factories.insert!(:org_node, %{identifier: ["active_org"]})

      archived_org =
        Factories.insert!(:org_node, %{
          identifier: ["archived_only"],
          archived_at: DateTime.utc_now() |> DateTime.truncate(:second)
        })

      nodes = Public.list_archived_nodes([])
      node_ids = Enum.map(nodes, & &1.id)

      refute org.id in node_ids
      assert archived_org.id in node_ids
    end
  end

  describe "archive management" do
    test "archive/1 sets archived_at timestamp" do
      org = Factories.insert!(:org_node, %{identifier: ["to_archive"]})

      {:ok, archived_org} = Public.archive(org)

      assert archived_org.archived_at != nil
    end

    test "archive/1 removes org from list_nodes" do
      org = Factories.insert!(:org_node, %{identifier: ["archive_list_test"]})

      nodes_before = Public.list_nodes([])
      assert org.id in Enum.map(nodes_before, & &1.id)

      {:ok, _} = Public.archive(org)

      nodes_after = Public.list_nodes([])
      refute org.id in Enum.map(nodes_after, & &1.id)
    end

    test "restore/1 clears archived_at timestamp" do
      org =
        Factories.insert!(:org_node, %{
          identifier: ["to_restore"],
          archived_at: DateTime.utc_now() |> DateTime.truncate(:second)
        })

      {:ok, restored_org} = Public.restore(org)

      assert restored_org.archived_at == nil
    end

    test "restore/1 adds org back to list_nodes" do
      org =
        Factories.insert!(:org_node, %{
          identifier: ["restore_list_test"],
          archived_at: DateTime.utc_now() |> DateTime.truncate(:second)
        })

      nodes_before = Public.list_nodes([])
      refute org.id in Enum.map(nodes_before, & &1.id)

      {:ok, _} = Public.restore(org)

      nodes_after = Public.list_nodes([])
      assert org.id in Enum.map(nodes_after, & &1.id)
    end
  end

  describe "owner management" do
    alias Systems.NextAction

    test "list_owners returns users with :owner role" do
      user = Factories.insert!(:member)
      org = Factories.insert!(:org_node, %{identifier: ["test_uni"]})
      Mica.Authorization.assign_role(user, org, :owner)

      owners = Public.list_owners(org)

      assert length(owners) == 1
      assert hd(owners).id == user.id
    end

    test "list_owners returns empty list when org has no auth_node" do
      org = %Org.NodeModel{id: 999, auth_node_id: nil}
      assert Public.list_owners(org) == []
    end

    test "list_orgs returns organisations where user is owner" do
      user = Factories.insert!(:member)
      org1 = Factories.insert!(:org_node, %{identifier: ["org1"]})
      org2 = Factories.insert!(:org_node, %{identifier: ["org2"]})
      _org3 = Factories.insert!(:org_node, %{identifier: ["org3"]})

      Mica.Authorization.assign_role(user, org1, :owner)
      Mica.Authorization.assign_role(user, org2, :owner)

      orgs = Public.list_orgs(user)

      assert length(orgs) == 2
      org_ids = Enum.map(orgs, & &1.id)
      assert org1.id in org_ids
      assert org2.id in org_ids
    end

    test "list_orgs returns empty list when user owns no organisations" do
      user = Factories.insert!(:member)
      _org = Factories.insert!(:org_node, %{identifier: ["some_org"]})

      assert Public.list_orgs(user) == []
    end

    test "assign_owner/2 assigns :owner role to user" do
      user = Factories.insert!(:member)
      org = Factories.insert!(:org_node, %{identifier: ["assign_owner_org"]})

      :ok = Public.assign_owner(org, user)

      owners = Public.list_owners(org)
      assert length(owners) == 1
      assert hd(owners).id == user.id
    end

    test "revoke_owner/2 removes :owner role from user" do
      user = Factories.insert!(:member)
      org = Factories.insert!(:org_node, %{identifier: ["revoke_owner_org"]})
      Mica.Authorization.assign_role(user, org, :owner)

      assert length(Public.list_owners(org)) == 1

      Public.revoke_owner(org, user)

      assert Enum.empty?(Public.list_owners(org))
    end

    test "assign_owner/2 does not create NextAction when no domain-matched users exist" do
      org =
        Factories.insert!(:org_node, %{
          identifier: ["assign_owner_nomatch_org"],
          domains: ["empty-org.test"]
        })

      owner = Factories.insert!(:member, %{email: "owner@other-domain.test"})

      :ok = Public.assign_owner(org, owner)

      next_actions =
        NextAction.Public.list_next_actions_by_type(owner, Org.NextActions.AddDomainMembers)

      assert Enum.empty?(next_actions)
    end

    test "owns_any?/1 returns true when user owns at least one org" do
      user = Factories.insert!(:member)
      org = Factories.insert!(:org_node, %{identifier: ["owns_any_org"]})
      Mica.Authorization.assign_role(user, org, :owner)

      assert Public.owns_any?(user)
    end

    test "owns_any?/1 returns false when user owns no orgs" do
      user = Factories.insert!(:member)
      _org = Factories.insert!(:org_node, %{identifier: ["not_owned_org"]})

      refute Public.owns_any?(user)
    end

    test "owns_any?/1 returns false for nil" do
      refute Public.owns_any?(nil)
    end

    test "can_manage?/2 returns true for org owner" do
      user = Factories.insert!(:member)
      org = Factories.insert!(:org_node, %{identifier: ["can_manage_owner_org"]})
      Mica.Authorization.assign_role(user, org, :owner)

      assert Public.can_manage?(org, user)
    end

    test "can_manage?/2 returns false for non-owner non-admin" do
      user = Factories.insert!(:member, %{email: "outsider@other.test"})
      org = Factories.insert!(:org_node, %{identifier: ["can_manage_outsider_org"]})

      refute Public.can_manage?(org, user)
    end

    test "can_manage?/2 returns false after the owner role is revoked" do
      user = Factories.insert!(:member, %{email: "ex@other.test"})
      org = Factories.insert!(:org_node, %{identifier: ["can_manage_revoked_org"]})
      Mica.Authorization.assign_role(user, org, :owner)

      assert Public.can_manage?(org, user)

      Public.revoke_owner(org, user)

      refute Public.can_manage?(org, user)
    end

    test "can_manage?/2 returns true for system admins regardless of org membership" do
      # System admin patterns are configured via :mica, :admins — set one
      # for the duration of this test so the email matches.
      original = Application.get_env(:mica, :admins, [])
      Application.put_env(:mica, :admins, ["*@admin-can-manage.test"])
      on_exit(fn -> Application.put_env(:mica, :admins, original) end)

      sysadmin = Factories.insert!(:member, %{email: "anyone@admin-can-manage.test"})
      org = Factories.insert!(:org_node, %{identifier: ["can_manage_sysadmin_org"]})

      assert Public.can_manage?(org, sysadmin)
    end
  end

  describe "member management" do
    test "add_member assigns :member role to user" do
      user = Factories.insert!(:member)
      org = Factories.insert!(:org_node, %{identifier: ["test_org"]})

      assert :ok = Public.add_member(org, user)
      assert Public.member?(org, user)
    end

    test "list_members returns users with :member role" do
      user1 = Factories.insert!(:member)
      user2 = Factories.insert!(:member)
      org = Factories.insert!(:org_node, %{identifier: ["members_org"]})

      Public.add_member(org, user1)
      Public.add_member(org, user2)

      members = Public.list_members(org)

      assert length(members) == 2
      member_ids = Enum.map(members, & &1.id)
      assert user1.id in member_ids
      assert user2.id in member_ids
    end

    test "list_members returns empty list when org has no auth_node" do
      org = %Org.NodeModel{id: 999, auth_node_id: nil}
      assert Public.list_members(org) == []
    end

    test "remove_member revokes :member role" do
      user = Factories.insert!(:member)
      org = Factories.insert!(:org_node, %{identifier: ["remove_org"]})

      Public.add_member(org, user)
      assert Public.member?(org, user)

      Public.remove_member(org, user)
      refute Public.member?(org, user)
    end

    test "member? returns true when user has :member role" do
      user = Factories.insert!(:member)
      org = Factories.insert!(:org_node, %{identifier: ["member_check"]})

      refute Public.member?(org, user)

      Public.add_member(org, user)
      assert Public.member?(org, user)
    end
  end

  describe "memberships" do
    setup do
      org = Factories.insert!(:org_node, %{identifier: ["memberships_org"]})
      %{org: org, support: Factories.insert!(:member), user: Factories.insert!(:member)}
    end

    test "add_member/3 records who added the member and when",
         %{org: org, support: support, user: user} do
      assert :ok = Public.add_member(org, user, support)

      assert [%{user: %{id: user_id}, added_by: %{id: added_by_id}, added_at: %NaiveDateTime{}}] =
               Public.list_memberships(org)

      assert user_id == user.id
      assert added_by_id == support.id
    end

    test "adding a member twice keeps one membership", %{org: org, support: support, user: user} do
      assert :ok = Public.add_member(org, user, support)
      assert :ok = Public.add_member(org, user, support)

      assert [_] = Public.list_memberships(org)
      assert [_] = Repo.all(Org.MembershipModel)
    end

    test "a member added before memberships were recorded has no added_by",
         %{org: org, user: user} do
      :ok = Mica.Authorization.assign_role(user, org, :member)

      assert [%{added_by: nil, added_at: %NaiveDateTime{}}] = Public.list_memberships(org)
    end

    test "remove_member/3 records who removed the member and when",
         %{org: org, support: support, user: user} do
      remover = Factories.insert!(:member)
      :ok = Public.add_member(org, user, support)

      Public.remove_member(org, user, remover)

      refute Public.member?(org, user)
      assert [] = Public.list_memberships(org)

      assert [%{removed_at: %DateTime{}, removed_by_id: removed_by_id, added_by_id: added_by_id}] =
               Repo.all(Org.MembershipModel)

      assert removed_by_id == remover.id
      assert added_by_id == support.id
    end

    test "a member whose role was removed some other way can be added again",
         %{org: org, support: support, user: user} do
      :ok = Public.add_member(org, user, support)
      # What remove_member/2 did before memberships were recorded.
      Mica.Authorization.remove_role!(user, org, :member)

      assert :ok = Public.add_member(org, user, support)

      assert Public.member?(org, user)
      assert [%{added_by: %{id: added_by_id}}] = Public.list_memberships(org)
      assert added_by_id == support.id

      assert [%{removed_at: %DateTime{}}, %{removed_at: nil}] =
               Repo.all(from(m in Org.MembershipModel, order_by: m.id))
    end

    test "a member added again gets a new membership", %{org: org, support: support, user: user} do
      owner = Factories.insert!(:member)
      :ok = Public.add_member(org, user, support)
      Public.remove_member(org, user, support)
      :ok = Public.add_member(org, user, owner)

      assert [%{added_by: %{id: added_by_id}}] = Public.list_memberships(org)
      assert added_by_id == owner.id
      assert 2 == Repo.aggregate(Org.MembershipModel, :count)
    end

    test "add_member/3 dispatches {:org_member, :added} with the organisation and the user",
         %{org: %{id: org_id} = org, support: support, user: %{id: user_id} = user} do
      isolate_signals()

      :ok = Public.add_member(org, user, support)

      assert %{org_node: %{id: ^org_id}, user: %{id: ^user_id}} =
               assert_signal_dispatched({:org_member, :added})
    end

    test "adding a member twice dispatches nothing the second time",
         %{org: org, support: support, user: user} do
      :ok = Public.add_member(org, user, support)
      isolate_signals()

      :ok = Public.add_member(org, user, support)

      refute_signal_dispatched({:org_member, :added})
    end

    test "remove_member/3 dispatches {:org_member, :removed} with the organisation and the user",
         %{org: %{id: org_id} = org, support: support, user: %{id: user_id} = user} do
      :ok = Public.add_member(org, user, support)
      isolate_signals()

      Public.remove_member(org, user, support)

      assert %{org_node: %{id: ^org_id}, user: %{id: ^user_id}} =
               assert_signal_dispatched({:org_member, :removed})
    end

    test "dispatches only once the change commits", %{org: org, support: support, user: user} do
      isolate_signals()

      {:error, :rolled_back, _, _} =
        Ecto.Multi.new()
        |> Ecto.Multi.run(:add, fn _, _ -> {:ok, Public.add_member(org, user, support)} end)
        |> Ecto.Multi.run(:rolled_back, fn _, _ -> {:error, :rolled_back} end)
        |> Repo.commit()

      refute Public.member?(org, user)
      refute_signal_dispatched({:org_member, :added})
    end
  end

  describe "research institutes" do
    setup do
      admin = Factories.insert!(:member, %{email: "admin1@example.org"})
      org = Factories.insert!(:org_node, %{identifier: ["research_institute_org"]})
      %{admin: admin, org: org}
    end

    test "a system admin marks an organisation and the mark records who and when",
         %{admin: admin, org: org} do
      assert {:ok, %{research_institute_at: %DateTime{}, research_institute_by_id: by_id} = org} =
               Public.mark_research_institute(org, true, admin)

      assert by_id == admin.id
      assert Org.NodeModel.research_institute?(org)
    end

    test "a system admin removes the mark", %{admin: admin, org: org} do
      {:ok, org} = Public.mark_research_institute(org, true, admin)

      assert {:ok, %{research_institute_at: nil, research_institute_by_id: nil}} =
               Public.mark_research_institute(org, false, admin)
    end

    test "an organisation owner can't set the mark", %{org: org} do
      owner = Factories.insert!(:member)
      :ok = Public.assign_owner(org, owner)

      assert {:error, :forbidden} = Public.mark_research_institute(org, true, owner)
      refute Org.NodeModel.research_institute?(Public.get_node!(org.id))
    end

    test "list_research_institutes/1 lists the marked organisations the user is a member of",
         %{admin: admin, org: org} do
      user = Factories.insert!(:member)
      other = Factories.insert!(:org_node, %{identifier: ["not_a_research_institute"]})
      {:ok, org} = Public.mark_research_institute(org, true, admin)
      :ok = Public.add_member(org, user, admin)
      :ok = Public.add_member(other, user, admin)

      assert [%{id: org_id}] = Public.list_research_institutes(user)
      assert org_id == org.id
    end

    test "a removed member no longer belongs to the research institute",
         %{admin: admin, org: org} do
      user = Factories.insert!(:member)
      {:ok, org} = Public.mark_research_institute(org, true, admin)
      :ok = Public.add_member(org, user, admin)

      Public.remove_member(org, user, admin)

      assert [] = Public.list_research_institutes(user)
    end

    test "removing the mark ends membership of a research institute",
         %{admin: admin, org: org} do
      user = Factories.insert!(:member)
      {:ok, org} = Public.mark_research_institute(org, true, admin)
      :ok = Public.add_member(org, user, admin)

      {:ok, _} = Public.mark_research_institute(org, false, admin)

      assert [] = Public.list_research_institutes(user)
      assert Public.member?(org, user)
    end

    test "an archived research institute doesn't count", %{admin: admin, org: org} do
      user = Factories.insert!(:member)
      {:ok, org} = Public.mark_research_institute(org, true, admin)
      :ok = Public.add_member(org, user, admin)

      {:ok, _} = Public.archive(org)

      assert [] = Public.list_research_institutes(user)
    end

    test "an owner who isn't a member doesn't belong to the research institute",
         %{admin: admin, org: org} do
      owner = Factories.insert!(:member)
      {:ok, org} = Public.mark_research_institute(org, true, admin)
      :ok = Public.assign_owner(org, owner)

      assert [] = Public.list_research_institutes(owner)
    end

    test "get_research_institute_membership/1 is the member's current membership",
         %{admin: admin, org: org} do
      user = Factories.insert!(:member)
      {:ok, org} = Public.mark_research_institute(org, true, admin)
      :ok = Public.add_member(org, user, admin)

      assert %Org.MembershipModel{org_id: org_id, removed_at: nil} =
               Public.get_research_institute_membership(user)

      assert org_id == org.id
    end

    test "get_research_institute_membership/1 is nil once the member is removed",
         %{admin: admin, org: org} do
      user = Factories.insert!(:member)
      {:ok, org} = Public.mark_research_institute(org, true, admin)
      :ok = Public.add_member(org, user, admin)
      Public.remove_member(org, user, admin)

      assert nil == Public.get_research_institute_membership(user)
    end

    test "get_research_institute_membership/1 skips an archived research institute",
         %{admin: admin, org: org} do
      user = Factories.insert!(:member)
      {:ok, org} = Public.mark_research_institute(org, true, admin)
      :ok = Public.add_member(org, user, admin)
      {:ok, _} = Public.archive(org)

      assert nil == Public.get_research_institute_membership(user)
    end
  end

  describe "NodeModel.names_changeset/2" do
    test "leaves identifier and domains unchanged" do
      org = Factories.insert!(:org_node, %{identifier: ["names_only"], domains: ["uni.test"]})

      changeset =
        Org.NodeModel.names_changeset(org, %{
          "identifier_string" => "other",
          "domains_string" => "gmail.com"
        })

      assert changeset.changes == %{}
    end
  end

  describe "domain matching" do
    test "find_domain_matched_users finds users by email domain" do
      user1 = Factories.insert!(:member, %{email: "test@vu.nl"})
      user2 = Factories.insert!(:member, %{email: "test@students.vu.nl"})
      _user3 = Factories.insert!(:member, %{email: "test@other.com"})

      matched = Public.find_domain_matched_users(["vu.nl", "students.vu.nl"], [])

      matched_ids = Enum.map(matched, & &1.id)
      assert user1.id in matched_ids
      assert user2.id in matched_ids
      assert length(matched) == 2
    end

    test "find_domain_matched_users excludes current members" do
      existing_member = Factories.insert!(:member, %{email: "existing@vu.nl"})
      new_user = Factories.insert!(:member, %{email: "new@vu.nl"})

      matched = Public.find_domain_matched_users(["vu.nl"], [existing_member])

      assert length(matched) == 1
      assert hd(matched).id == new_user.id
    end

    test "find_domain_matched_users returns empty for nil domains" do
      assert Public.find_domain_matched_users(nil, []) == []
    end

    test "find_domain_matched_users returns empty for empty domains" do
      assert Public.find_domain_matched_users([], []) == []
    end

    test "find_domain_matched_users matches a domain literally" do
      Factories.insert!(:member, %{email: "one@uni.test"})
      Factories.insert!(:member, %{email: "two@uniXtest"})
      Factories.insert!(:member, %{email: "three@uni\\test"})

      assert [] = Public.find_domain_matched_users(["%"], [])
      assert [] = Public.find_domain_matched_users(["uni_test"], [])
      assert [] = Public.find_domain_matched_users(["uni\\\\test"], [])
      assert [%{email: "three@uni\\test"}] = Public.find_domain_matched_users(["uni\\test"], [])
    end
  end

  describe "NodeModel.changeset/2 domains" do
    setup do
      %{org: Factories.insert!(:org_node, %{identifier: ["domains_org"], domains: ["uni.test"]})}
    end

    test "takes domain names", %{org: org} do
      changeset =
        Org.NodeModel.changeset(org, %{
          "domains_string" => "uni.nl mail.uni-a.nl, xn--80ak6aa92e.com"
        })

      assert changeset.valid?
      assert changeset.changes.domains == ["uni.nl", "mail.uni-a.nl", "xn--80ak6aa92e.com"]
    end

    test "refuses what isn't a domain name", %{org: org} do
      for domains <- ["%", "uni_test.nl", "@uni.nl", "uni", "uni..nl", "-uni.nl", "uni.nl %"] do
        changeset = Org.NodeModel.changeset(org, %{"domains_string" => domains})

        refute changeset.valid?, "#{domains} was taken as a domain"
        assert Keyword.has_key?(changeset.errors, :domains_string)
      end
    end
  end

  describe "sync_next_actions_for_new_user/1" do
    alias Systems.NextAction

    test "does not create NextAction when new user's domain doesn't match" do
      # Create an org with a unique domain
      org =
        Factories.insert!(:org_node, %{
          identifier: ["nomatch_org"],
          domains: ["unique-nomatch.test"]
        })

      # Create an owner for the org
      owner = Factories.insert!(:member)
      Mica.Authorization.assign_role(owner, org, :owner)

      # Create a new user with non-matching domain
      new_user = Factories.insert!(:member, %{email: "newuser@other-domain.test"})

      # Sync next actions for the new user
      Public.sync_next_actions_for_new_user(new_user)

      # Verify the owner has no NextAction (since no domains match)
      next_actions =
        NextAction.Public.list_next_actions_by_type(owner, Org.NextActions.AddDomainMembers)

      assert Enum.empty?(next_actions)
    end
  end
end
