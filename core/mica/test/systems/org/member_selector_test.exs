defmodule Systems.Org.MemberSelectorTest do
  use Mica.DataCase, async: true

  alias Frameworks.Audience
  alias Systems.Org

  setup do
    org = Factories.insert!(:org_node, %{identifier: ["audience_org"]})
    member = Factories.insert!(:creator)
    :ok = Org.Public.add_member(org, member)
    %{org: org, member: member}
  end

  defp org_member(slug), do: Audience.new(org_member: slug)

  test "Org offers it as org_member" do
    assert Mica.SaaS.audience_selectors()[:org_member] == Org.MemberSelector
  end

  test "allows a member of the organisation", %{member: member} do
    assert Audience.allows?(org_member(:audience_org), member)
  end

  test "doesn't allow someone outside the organisation" do
    refute Audience.allows?(org_member(:audience_org), Factories.insert!(:creator))
  end

  test "doesn't allow an owner who isn't a member", %{org: org} do
    owner = Factories.insert!(:creator)
    Mica.Authorization.assign_role(owner, org, :owner)

    refute Audience.allows?(org_member(:audience_org), owner)
  end

  test "doesn't allow a member of another organisation", %{member: member} do
    other = Factories.insert!(:org_node, %{identifier: ["other_org"]})
    outsider = Factories.insert!(:creator)
    :ok = Org.Public.add_member(other, outsider)

    refute Audience.allows?(org_member(:audience_org), outsider)
    refute Audience.allows?(org_member(:other_org), member)
  end

  test "doesn't allow a member after removal", %{org: org, member: member} do
    Org.Public.remove_member(org, member)

    refute Audience.allows?(org_member(:audience_org), member)
  end

  test "an archived organisation allows no one", %{org: org, member: member} do
    {:ok, _} = Org.Public.archive(org)

    refute Audience.allows?(org_member(:audience_org), member)
  end

  test "matches the identifier, not the organisation's name or a longer identifier" do
    named = Factories.insert!(:org_node, %{identifier: ["audience_org_2", "x"]})
    member = Factories.insert!(:creator)
    :ok = Org.Public.add_member(named, member)

    refute Audience.allows?(org_member(:audience_org_2), member)
  end

  test "an unknown organisation allows no one", %{member: member} do
    refute Audience.allows?(org_member(:unknown_org), member)
  end

  test "a string slug lets no one in", %{member: member} do
    refute Audience.allows?(org_member("audience_org"), member)
  end
end
