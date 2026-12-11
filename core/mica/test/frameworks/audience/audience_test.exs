defmodule Frameworks.AudienceTest do
  # identity_provider/1's tests configure the sign-in methods
  use Mica.DataCase, async: false

  alias Frameworks.Audience
  alias Systems.Pool

  setup do
    pool = insert_pool("Audience Pool", ["audience_pool"])
    owner = insert_owner(pool)

    researcher = Factories.insert!(:creator)
    :ok = Pool.Public.add_researcher(pool, researcher, owner)

    %{pool: pool, owner: owner, researcher: researcher}
  end

  defp insert_pool(name, org_identifier) do
    org_node = Factories.build(:org_node, %{identifier: org_identifier})
    Factories.insert!(:pool, %{name: name, director: :citizen, org_node: org_node})
  end

  defp insert_owner(%{org: org}) do
    owner = Factories.insert!(:creator)
    Mica.Authorization.assign_role(owner, org, :owner)
    owner
  end

  describe "everyone/0" do
    test "allows everyone", %{owner: owner, researcher: researcher} do
      member = Factories.insert!(:member)

      for user <- [owner, researcher, member] do
        assert Audience.allows?(Audience.everyone(), user)
      end
    end
  end

  describe "pool_member/1" do
    test "allows a researcher on the pool's list", %{researcher: researcher} do
      assert Audience.allows?(Audience.pool_member(:audience_pool), researcher)
    end

    test "doesn't allow a pool manager who isn't on the list", %{owner: owner} do
      refute Audience.allows?(Audience.pool_member(:audience_pool), owner)
    end

    test "doesn't allow a system admin who isn't on the list" do
      admin = Factories.insert!(:admin, %{email: "audience-admin@example.org"})

      refute Audience.allows?(Audience.pool_member(:audience_pool), admin)
    end

    test "doesn't allow a participant of the pool", %{pool: pool} do
      participant = Factories.insert!(:member)
      Pool.Public.add_participant!(pool, participant)

      refute Audience.allows?(Audience.pool_member(:audience_pool), participant)
    end

    test "doesn't allow a researcher after removal", %{
      pool: pool,
      owner: owner,
      researcher: researcher
    } do
      :ok = Pool.Public.remove_researcher(pool, researcher, owner)

      refute Audience.allows?(Audience.pool_member(:audience_pool), researcher)
    end

    test "doesn't allow a researcher on another pool's list", %{owner: owner} do
      other_pool = Factories.insert!(:pool, %{name: "Other Pool", director: :citizen})
      Mica.Authorization.assign_role(owner, other_pool.org, :owner)
      other_researcher = Factories.insert!(:creator)
      :ok = Pool.Public.add_researcher(other_pool, other_researcher, owner)

      refute Audience.allows?(Audience.pool_member(:audience_pool), other_researcher)
    end

    test "an unknown pool allows no one", %{researcher: researcher} do
      refute Audience.allows?(Audience.pool_member(:unknown_pool), researcher)
    end

    test "a pool of another organisation renamed to the same slug doesn't block the list", %{
      researcher: researcher
    } do
      look_alike = insert_pool("Look-alike", ["look_alike"])
      Pool.Public.update!(look_alike, %{name: "AUDIENCE POOL"})

      assert Audience.allows?(Audience.pool_member(:audience_pool), researcher)
    end

    test "a pool of another organisation renamed to a free slug doesn't let its researchers in",
         %{pool: pool} do
      Pool.Public.update!(pool, %{name: "Audience Pool 2025"})

      look_alike = insert_pool("Look-alike", ["look_alike"])
      look_alike_owner = insert_owner(look_alike)
      Pool.Public.update!(look_alike, %{name: "audience pool"})
      :ok = Pool.Public.add_researcher(look_alike, look_alike_owner, look_alike_owner)

      refute Audience.allows?(Audience.pool_member(:audience_pool), look_alike_owner)
    end
  end

  describe "pool_member/1 guards" do
    test "crashes on a string slug" do
      assert_raise FunctionClauseError, fn -> Audience.pool_member("audience_pool") end
    end
  end

  describe "identity_provider/1" do
    setup do
      account = Application.get_env(:mica, :account)

      on_exit(fn ->
        if account,
          do: Application.put_env(:mica, :account, account),
          else: Application.delete_env(:mica, :account)
      end)

      Application.put_env(:mica, :account,
        auth_methods: %{
          centerdata: %{provider: true, satellite: true},
          mock: %{provider: true, satellite: false}
        }
      )

      :ok
    end

    defp signed_in_with_centerdata(user) do
      Repo.insert!(%Systems.Account.Auth.Centerdata.UserModel{user: user, sub: "sub-#{user.id}"})
      user
    end

    test "allows a user linked to the sign-in method", %{researcher: researcher} do
      user = signed_in_with_centerdata(researcher)

      assert Audience.allows?(Audience.identity_provider(:centerdata), user)
    end

    test "doesn't allow a user who never signed in with it", %{researcher: researcher} do
      _other = signed_in_with_centerdata(Factories.insert!(:creator))

      refute Audience.allows?(Audience.identity_provider(:centerdata), researcher)
    end

    test "a method without a satellite, or one that isn't configured, allows no one",
         %{researcher: researcher} do
      user = signed_in_with_centerdata(researcher)

      refute Audience.allows?(Audience.identity_provider(:mock), user)
      refute Audience.allows?(Audience.identity_provider(:surfconext), user)
    end
  end

  describe "org_member/1" do
    setup do
      org = Factories.insert!(:org_node, %{identifier: ["audience_org"]})
      member = Factories.insert!(:creator)
      :ok = Systems.Org.Public.add_member(org, member)
      %{org: org, member: member}
    end

    test "allows a member of the organisation", %{member: member} do
      assert Audience.allows?(Audience.org_member(:audience_org), member)
    end

    test "doesn't allow someone outside the organisation", %{researcher: researcher} do
      refute Audience.allows?(Audience.org_member(:audience_org), researcher)
    end

    test "doesn't allow an owner who isn't a member", %{org: org} do
      owner = Factories.insert!(:creator)
      Mica.Authorization.assign_role(owner, org, :owner)

      refute Audience.allows?(Audience.org_member(:audience_org), owner)
    end

    test "doesn't allow a member of another organisation", %{member: member} do
      other = Factories.insert!(:org_node, %{identifier: ["other_org"]})
      outsider = Factories.insert!(:creator)
      :ok = Systems.Org.Public.add_member(other, outsider)

      refute Audience.allows?(Audience.org_member(:audience_org), outsider)
      refute Audience.allows?(Audience.org_member(:other_org), member)
    end

    test "doesn't allow a member after removal", %{org: org, member: member} do
      Systems.Org.Public.remove_member(org, member)

      refute Audience.allows?(Audience.org_member(:audience_org), member)
    end

    test "an archived organisation allows no one", %{org: org, member: member} do
      {:ok, _} = Systems.Org.Public.archive(org)

      refute Audience.allows?(Audience.org_member(:audience_org), member)
    end

    test "matches the identifier, not the organisation's name or a longer identifier" do
      named = Factories.insert!(:org_node, %{identifier: ["audience_org_2", "x"]})
      member = Factories.insert!(:creator)
      :ok = Systems.Org.Public.add_member(named, member)

      refute Audience.allows?(Audience.org_member(:audience_org_2), member)
    end

    test "an unknown organisation allows no one", %{member: member} do
      refute Audience.allows?(Audience.org_member(:unknown_org), member)
    end

    test "crashes on a string slug" do
      assert_raise FunctionClauseError, fn -> Audience.org_member("audience_org") end
    end
  end

  describe "allows?/2" do
    test "doesn't allow a visitor without an account" do
      refute Audience.allows?(Audience.everyone(), nil)
    end

    test "allows only a user who meets every condition", %{owner: owner, researcher: researcher} do
      other_pool = insert_pool("Other Pool", ["other_pool"])
      Mica.Authorization.assign_role(owner, other_pool.org, :owner)

      audience = %Audience{
        conditions: [{:pool_member, :audience_pool}, {:pool_member, :other_pool}]
      }

      refute Audience.allows?(audience, researcher)

      :ok = Pool.Public.add_researcher(other_pool, researcher, owner)

      assert Audience.allows?(audience, researcher)
    end

    test "a condition whose selector the SaaS doesn't offer lets no one in and is logged",
         %{researcher: researcher} do
      audience = Audience.new(no_such_selector: :anything)

      log =
        ExUnit.CaptureLog.capture_log(fn ->
          refute Audience.allows?(audience, researcher)
        end)

      assert log =~ "no selector :no_such_selector"
      assert Audience.unknown_selectors(audience) == [:no_such_selector]
    end
  end

  describe "selectors" do
    test "Mica offers pool_member, identity_provider and org_member" do
      assert %{
               pool_member: Systems.Pool.MemberSelector,
               identity_provider: Systems.Account.IdentityProviderSelector,
               org_member: Systems.Org.MemberSelector
             } = Mica.SaaS.audience_selectors()
    end

    test "every assignment template's Audience names only selectors the SaaS offers" do
      for id <- Systems.Assignment.Templates.values() do
        audience =
          id
          |> Systems.Assignment.Private.get_template()
          |> Systems.Assignment.Template.audience()

        assert Audience.unknown_selectors(audience) == [], inspect(id)
      end
    end

    test "new/1 refuses a condition that isn't {selector, arg} with an atom selector" do
      assert_raise ArgumentError, fn -> Audience.new([{"pool_member", :citizens}]) end
      assert_raise ArgumentError, fn -> Audience.new([:org_member]) end
    end

    test "a selector given an argument it doesn't take lets no one in", %{researcher: researcher} do
      for name <- [:pool_member, :org_member, :identity_provider] do
        refute Audience.allows?(Audience.new([{name, "not an atom"}]), researcher), inspect(name)
      end
    end
  end
end
