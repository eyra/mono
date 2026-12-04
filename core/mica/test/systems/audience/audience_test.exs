defmodule Systems.AudienceTest do
  use Mica.DataCase, async: true

  alias Systems.Audience
  alias Systems.Pool

  setup do
    pool = Factories.insert!(:pool, %{name: "Audience Pool", director: :citizen})
    owner = Factories.insert!(:creator)
    Mica.Authorization.assign_role(owner, pool.org, :owner)

    researcher = Factories.insert!(:creator)
    :ok = Pool.Public.add_researcher(pool, researcher, owner)

    %{pool: pool, owner: owner, researcher: researcher}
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
  end

  describe "pool_member/1 guards" do
    test "crashes on a string slug" do
      assert_raise FunctionClauseError, fn -> Audience.pool_member("audience_pool") end
    end
  end

  describe "allows?/2" do
    test "allows only a user who meets every condition", %{owner: owner, researcher: researcher} do
      other_pool = Factories.insert!(:pool, %{name: "Other Pool", director: :citizen})
      Mica.Authorization.assign_role(owner, other_pool.org, :owner)

      audience = %Audience{
        conditions: [{:pool_member, :audience_pool}, {:pool_member, :other_pool}]
      }

      refute Audience.allows?(audience, researcher)

      :ok = Pool.Public.add_researcher(other_pool, researcher, owner)

      assert Audience.allows?(audience, researcher)
    end
  end
end
