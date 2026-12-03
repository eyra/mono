defmodule Systems.Org.MemberViewBuilderTest do
  @moduledoc """
  Coverage for FX#9905891585 — search bar + filter chips on the Members
  tab. The builder must filter members by chip (OR semantics across the
  set) and by search query, cap the rendered list at 50, and report the
  uncapped count.
  """
  use Mica.DataCase

  alias Mica.Factories
  alias Systems.Account
  alias Systems.Org

  setup do
    org =
      Factories.insert!(:org_node, %{
        identifier: ["user_view_builder_test_org"],
        domains: ["builder-test.org"]
      })

    current_user = Factories.insert!(:creator)

    %{org: org, assigns: %{current_user: current_user, locale: :en}}
  end

  describe "view_model/2 baseline" do
    test "returns the standard view-model keys", %{org: org, assigns: assigns} do
      vm = Org.MemberViewBuilder.view_model(org, assigns)

      assert is_list(vm.people)
      assert is_list(vm.users)
      assert is_integer(vm.user_count)
      assert is_list(vm.filter_labels)
      assert is_binary(vm.search_placeholder)
      assert vm.query_string == ""
    end

    test "people is empty when the org has no members", %{org: org, assigns: assigns} do
      vm = Org.MemberViewBuilder.view_model(org, assigns)
      assert vm.people == []
      assert vm.user_count == 0
    end

    test "users includes participants, not only creators", %{org: org, assigns: assigns} do
      participant = Factories.insert!(:member, %{creator: false})
      creator = Factories.insert!(:creator)

      vm = Org.MemberViewBuilder.view_model(org, assigns)

      user_ids = Enum.map(vm.users, & &1.id)
      assert participant.id in user_ids
      assert creator.id in user_ids
    end
  end

  describe "view_model/2 info" do
    test "shows who added each member", %{org: org, assigns: assigns} do
      support = Factories.insert!(:creator)
      member = Factories.insert!(:creator, %{email: "researcher@builder-test.org"})
      :ok = Org.Public.add_member(org, member, support)

      vm = Org.MemberViewBuilder.view_model(org, assigns)

      assert vm.info[member.id] =~ "Added by #{Account.User.label(support)}"
    end

    test "puts the comma right after a name that is only a first name",
         %{org: org, assigns: assigns} do
      owner =
        Factories.insert!(:creator, %{
          displayname: "test",
          profile: %Account.UserProfileModel{fullname: "test "}
        })

      member = Factories.insert!(:creator, %{email: "first-name@builder-test.org"})
      :ok = Org.Public.add_member(org, member, owner)

      vm = Org.MemberViewBuilder.view_model(org, assigns)

      assert vm.info[member.id] =~ ~r/^Added by test, /
    end

    test "puts the comma right after a full name", %{org: org, assigns: assigns} do
      owner =
        Factories.insert!(:creator, %{
          displayname: "Iris",
          profile: %Account.UserProfileModel{fullname: "Iris van der Veen"}
        })

      member = Factories.insert!(:creator, %{email: "full-name@builder-test.org"})
      :ok = Org.Public.add_member(org, member, owner)

      vm = Org.MemberViewBuilder.view_model(org, assigns)

      assert vm.info[member.id] =~ ~r/^Added by Iris van der Veen, /
    end

    test "shows when a member was added in Amsterdam time", %{org: org, assigns: assigns} do
      member = Factories.insert!(:creator, %{email: "late@builder-test.org"})
      :ok = Org.Public.add_member(org, member)
      # 23:30 UTC on a winter Thursday is 00:30 on Friday in Amsterdam.
      backdate_role_assignment!(org, member, ~N[2026-01-15 23:30:00])

      vm = Org.MemberViewBuilder.view_model(org, assigns)

      assert vm.info[member.id] =~ "Friday, January 16"
    end

    test "shows only when a member was added if nobody is recorded", %{org: org, assigns: assigns} do
      member = Factories.insert!(:creator, %{email: "seeded@builder-test.org"})
      :ok = Org.Public.add_member(org, member)

      vm = Org.MemberViewBuilder.view_model(org, assigns)

      assert vm.info[member.id] =~ "Added"
      refute vm.info[member.id] =~ "Added by"
    end
  end

  describe "view_model/2 cap" do
    test "caps the rendered members list at 50 but user_count reflects the full total",
         %{org: org, assigns: assigns} do
      for i <- 1..60 do
        creator = Factories.insert!(:creator, %{email: "cap_user_#{i}@builder-test.org"})
        Org.Public.add_member(org, creator)
      end

      vm = Org.MemberViewBuilder.view_model(org, assigns)

      assert length(vm.people) == 50
      assert vm.user_count == 60
    end
  end

  describe "view_model/2 :external filter" do
    test "narrows to members whose email is outside the org's domains",
         %{org: org, assigns: assigns} do
      internal = Factories.insert!(:creator, %{email: "alice@builder-test.org"})
      external = Factories.insert!(:creator, %{email: "alice@elsewhere.example"})
      Org.Public.add_member(org, internal)
      Org.Public.add_member(org, external)

      vm = Org.MemberViewBuilder.view_model(org, Map.put(assigns, :active_filters, [:external]))

      member_emails = Enum.map(vm.people, & &1.email)
      assert external.email in member_emails
      refute internal.email in member_emails
    end
  end

  describe "view_model/2 :recent filter" do
    test "includes members added this week", %{org: org, assigns: assigns} do
      member = Factories.insert!(:creator, %{email: "recent@builder-test.org"})
      Org.Public.add_member(org, member)

      vm = Org.MemberViewBuilder.view_model(org, Map.put(assigns, :active_filters, [:recent]))

      member_emails = Enum.map(vm.people, & &1.email)
      assert member.email in member_emails
    end

    test "excludes members whose role was granted before the start of this week",
         %{org: org, assigns: assigns} do
      member = Factories.insert!(:creator, %{email: "older@builder-test.org"})
      Org.Public.add_member(org, member)

      backdate_role_assignment!(org, member, ~N[2020-01-01 00:00:00])

      vm = Org.MemberViewBuilder.view_model(org, Map.put(assigns, :active_filters, [:recent]))

      member_emails = Enum.map(vm.people, & &1.email)
      refute member.email in member_emails
    end
  end

  describe "view_model/2 OR semantics across chips" do
    test ":external + :recent returns members matching either chip",
         %{org: org, assigns: assigns} do
      external_old = Factories.insert!(:creator, %{email: "external@elsewhere.example"})
      internal_recent = Factories.insert!(:creator, %{email: "internal@builder-test.org"})
      internal_old = Factories.insert!(:creator, %{email: "old@builder-test.org"})

      Org.Public.add_member(org, external_old)
      Org.Public.add_member(org, internal_recent)
      Org.Public.add_member(org, internal_old)

      backdate_role_assignment!(org, external_old, ~N[2020-01-01 00:00:00])
      backdate_role_assignment!(org, internal_old, ~N[2020-01-01 00:00:00])

      vm =
        Org.MemberViewBuilder.view_model(
          org,
          Map.put(assigns, :active_filters, [:external, :recent])
        )

      member_emails = Enum.map(vm.people, & &1.email)
      assert external_old.email in member_emails
      assert internal_recent.email in member_emails
      refute internal_old.email in member_emails
    end
  end

  describe "view_model/2 search" do
    test "narrows the list by matching the email", %{org: org, assigns: assigns} do
      match = Factories.insert!(:creator, %{email: "needle@builder-test.org"})
      other = Factories.insert!(:creator, %{email: "haystack@builder-test.org"})
      Org.Public.add_member(org, match)
      Org.Public.add_member(org, other)

      vm = Org.MemberViewBuilder.view_model(org, Map.put(assigns, :query, ["needle"]))

      member_emails = Enum.map(vm.people, & &1.email)
      assert match.email in member_emails
      refute other.email in member_emails
    end
  end

  defp backdate_role_assignment!(org, user, %NaiveDateTime{} = at) do
    import Ecto.Query, only: [from: 2]

    {1, _} =
      from(ra in Mica.Authorization.RoleAssignment,
        where:
          ra.node_id == ^org.auth_node_id and
            ra.principal_id == ^user.id and
            ra.role == :member
      )
      |> Mica.Repo.update_all(set: [inserted_at: at])
  end
end
