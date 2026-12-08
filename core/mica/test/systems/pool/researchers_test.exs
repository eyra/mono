defmodule Systems.Pool.ResearchersTest do
  use Mica.DataCase, async: false

  import Frameworks.Signal.TestHelper

  alias Systems.NextAction
  alias Systems.Pool

  setup do
    pool = Factories.insert!(:pool, %{name: "Citizens", director: :citizen})
    owner = Factories.insert!(:creator)
    Mica.Authorization.assign_role(owner, pool.org, :owner)

    %{pool: pool, owner: owner, researcher: Factories.insert!(:creator)}
  end

  # The user's CreateStudies To-dos as stored. Their view model builds a `~m`
  # path, which needs a SaaS: `mica_saas/test/systems/pool/create_studies_test.exs`.
  defp next_actions(%{id: user_id}) do
    action = to_string(Pool.NextActions.CreateStudies)

    from(na in NextAction.Model, where: na.user_id == ^user_id and na.action == ^action)
    |> Repo.all()
  end

  defp current_record(%{id: pool_id}, %{id: user_id}) do
    from(r in Pool.ResearcherModel,
      where: r.pool_id == ^pool_id and r.user_id == ^user_id and is_nil(r.removed_at)
    )
    |> Repo.one()
  end

  describe "add_researcher/3" do
    test "an owner of the pool's organisation puts a researcher on the list", %{
      pool: pool,
      owner: %{id: owner_id} = owner,
      researcher: %{id: researcher_id} = researcher
    } do
      assert :ok = Pool.Public.add_researcher(pool, researcher, owner)

      assert Pool.Public.researcher?(pool, researcher)

      assert [
               %{
                 user: %{id: ^researcher_id, profile: %{fullname: _}},
                 invited_by: %{id: ^owner_id, profile: %{fullname: _}},
                 invited_at: %NaiveDateTime{}
               }
             ] = Pool.Public.list_researchers(pool)
    end

    test "a system admin can add a researcher", %{pool: pool, researcher: researcher} do
      admin = Factories.insert!(:admin, %{email: "admin1@example.org"})

      assert :ok = Pool.Public.add_researcher(pool, researcher, admin)
      assert Pool.Public.researcher?(pool, researcher)
    end

    test "gives the researcher the To-do keyed by the pool", %{
      pool: %{id: pool_id} = pool,
      owner: owner,
      researcher: researcher
    } do
      key = "#{pool_id}"

      :ok = Pool.Public.add_researcher(pool, researcher, owner)

      assert [%{key: ^key, params: %{"pool_id" => ^pool_id, "pool_name" => "Citizens"}}] =
               next_actions(researcher)
    end

    test "dispatches {:pool, :researchers_updated}", %{
      pool: %{id: pool_id} = pool,
      owner: owner,
      researcher: %{id: researcher_id} = researcher
    } do
      isolate_signals()

      :ok = Pool.Public.add_researcher(pool, researcher, owner)

      assert %{pool: %{id: ^pool_id}, user: %{id: ^researcher_id}} =
               assert_signal_dispatched({:pool, :researchers_updated})
    end

    test "someone already on the list stays on it unchanged", %{
      pool: pool,
      owner: owner,
      researcher: researcher
    } do
      :ok = Pool.Public.add_researcher(pool, researcher, owner)
      isolate_signals()

      assert :ok = Pool.Public.add_researcher(pool, researcher, owner)

      assert [_] = Pool.Public.list_researchers(pool)
      assert [%{id: _}] = Repo.all(from(r in Pool.ResearcherModel, where: r.pool_id == ^pool.id))
      assert [%NextAction.Model{count: 1}] = Repo.all(NextAction.Model)
      refute_signal_dispatched({:pool, :researchers_updated})
    end

    test "sends the To-do's and the list's signals only once the add commits", %{
      pool: pool,
      owner: owner,
      researcher: researcher
    } do
      isolate_signals()

      {:error, :rolled_back, _, _} =
        Ecto.Multi.new()
        |> Ecto.Multi.run(:add, fn _, _ ->
          {:ok, Pool.Public.add_researcher(pool, researcher, owner)}
        end)
        |> Ecto.Multi.run(:rolled_back, fn _, _ -> {:error, :rolled_back} end)
        |> Repo.commit()

      refute Pool.Public.researcher?(pool, researcher)
      assert [] = next_actions(researcher)
      refute_signal_dispatched({:next_action, :created})
      refute_signal_dispatched({:pool, :researchers_updated})
    end

    test "sends the To-do's signal on add", %{pool: pool, owner: owner, researcher: researcher} do
      isolate_signals()

      :ok = Pool.Public.add_researcher(pool, researcher, owner)

      assert_signal_dispatched({:next_action, :created})
    end

    test "two adds of the same researcher at the same moment both return :ok", %{
      pool: pool,
      owner: owner,
      researcher: researcher
    } do
      Ecto.Adapters.SQL.Sandbox.mode(Mica.Repo, {:shared, self()})

      results =
        [
          Task.async(fn -> Pool.Public.add_researcher(pool, researcher, owner) end),
          Task.async(fn -> Pool.Public.add_researcher(pool, researcher, owner) end)
        ]
        |> Task.await_many()

      assert [:ok, :ok] = results
      assert [_] = Pool.Public.list_researchers(pool)
      assert [_] = Repo.all(from(r in Pool.ResearcherModel, where: r.pool_id == ^pool.id))
      assert [%NextAction.Model{count: 1}] = next_actions(researcher)
    end

    test "refuses a participant account", %{pool: pool, owner: owner} do
      participant = Factories.insert!(:member)
      isolate_signals()

      assert {:error, :participant_account} = Pool.Public.add_researcher(pool, participant, owner)

      refute Pool.Public.researcher?(pool, participant)
      assert [] = Pool.Public.list_researchers(pool)
      assert [] = next_actions(participant)
      refute_signal_dispatched({:pool, :researchers_updated})
    end

    test "refuses a call from someone who can't manage the pool", %{
      pool: pool,
      researcher: researcher
    } do
      other_researcher = Factories.insert!(:creator)
      isolate_signals()

      assert {:error, :forbidden} = Pool.Public.add_researcher(pool, researcher, other_researcher)
      assert {:error, :forbidden} = Pool.Public.add_researcher(pool, researcher, researcher)

      assert [] = Pool.Public.list_researchers(pool)
      assert [] = next_actions(researcher)
      refute_signal_dispatched({:pool, :researchers_updated})
    end

    test "refuses an owner of another organisation", %{pool: pool, researcher: researcher} do
      other_pool = Factories.insert!(:pool, %{name: "other_pool", director: :citizen})
      other_owner = Factories.insert!(:creator)
      Mica.Authorization.assign_role(other_owner, other_pool.org, :owner)

      assert {:error, :forbidden} = Pool.Public.add_researcher(pool, researcher, other_owner)
      refute Pool.Public.researcher?(pool, researcher)
    end

    test "a researcher added again after removal gets a new record", %{
      pool: pool,
      owner: owner,
      researcher: researcher
    } do
      other_owner = Factories.insert!(:creator)
      Mica.Authorization.assign_role(other_owner, pool.org, :owner)
      other_owner_id = other_owner.id

      :ok = Pool.Public.add_researcher(pool, researcher, owner)
      :ok = Pool.Public.remove_researcher(pool, researcher, owner)
      :ok = Pool.Public.add_researcher(pool, researcher, other_owner)

      assert [%{invited_by: %{id: ^other_owner_id}}] = Pool.Public.list_researchers(pool)
      assert [_] = next_actions(researcher)
    end
  end

  describe "remove_researcher/3" do
    setup %{pool: pool, owner: owner, researcher: researcher} do
      :ok = Pool.Public.add_researcher(pool, researcher, owner)
      :ok
    end

    test "takes the researcher off the list and records who removed them", %{
      pool: pool,
      owner: %{id: owner_id} = owner,
      researcher: researcher
    } do
      %{id: record_id} = current_record(pool, researcher)

      assert :ok = Pool.Public.remove_researcher(pool, researcher, owner)

      refute Pool.Public.researcher?(pool, researcher)
      assert [] = Pool.Public.list_researchers(pool)

      assert %{removed_at: %DateTime{}, removed_by_id: ^owner_id} =
               Repo.get!(Pool.ResearcherModel, record_id)
    end

    test "sends the To-do's and the list's signals only once the removal commits", %{
      pool: pool,
      owner: owner,
      researcher: researcher
    } do
      isolate_signals()

      {:error, :rolled_back, _, _} =
        Ecto.Multi.new()
        |> Ecto.Multi.run(:remove, fn _, _ ->
          {:ok, Pool.Public.remove_researcher(pool, researcher, owner)}
        end)
        |> Ecto.Multi.run(:rolled_back, fn _, _ -> {:error, :rolled_back} end)
        |> Repo.commit()

      assert Pool.Public.researcher?(pool, researcher)
      assert [_] = next_actions(researcher)
      refute_signal_dispatched({:next_action, :cleared})
      refute_signal_dispatched({:pool, :researchers_updated})
    end

    test "sends the To-do's signal on removal", %{
      pool: pool,
      owner: owner,
      researcher: researcher
    } do
      isolate_signals()

      :ok = Pool.Public.remove_researcher(pool, researcher, owner)

      assert_signal_dispatched({:next_action, :cleared})
    end

    test "clears the researcher's To-do", %{pool: pool, owner: owner, researcher: researcher} do
      assert [_] = next_actions(researcher)

      :ok = Pool.Public.remove_researcher(pool, researcher, owner)

      assert [] = next_actions(researcher)
    end

    test "dispatches {:pool, :researchers_updated}", %{
      pool: %{id: pool_id} = pool,
      owner: owner,
      researcher: researcher
    } do
      isolate_signals()

      :ok = Pool.Public.remove_researcher(pool, researcher, owner)

      assert %{pool: %{id: ^pool_id}} = assert_signal_dispatched({:pool, :researchers_updated})
    end

    test "refuses a call from someone who can't manage the pool", %{
      pool: pool,
      researcher: researcher
    } do
      other_researcher = Factories.insert!(:creator)
      isolate_signals()

      assert {:error, :forbidden} =
               Pool.Public.remove_researcher(pool, researcher, other_researcher)

      assert {:error, :forbidden} = Pool.Public.remove_researcher(pool, researcher, researcher)

      assert Pool.Public.researcher?(pool, researcher)
      assert [_] = next_actions(researcher)
      refute_signal_dispatched({:pool, :researchers_updated})
    end

    test "someone not on the list changes nothing", %{pool: pool, owner: owner} do
      stranger = Factories.insert!(:creator)
      isolate_signals()

      assert :ok = Pool.Public.remove_researcher(pool, stranger, owner)

      assert [_] = Pool.Public.list_researchers(pool)
      refute_signal_dispatched({:pool, :researchers_updated})
    end
  end

  describe "pools of the same organisation" do
    setup %{pool: pool} do
      %{
        pool_b:
          Factories.insert!(:pool, %{name: "pool_b", director: :citizen, org_node: pool.org})
      }
    end

    test "being on pool A's list gives nothing in pool B", %{
      pool: pool,
      pool_b: pool_b,
      owner: owner,
      researcher: researcher
    } do
      :ok = Pool.Public.add_researcher(pool, researcher, owner)

      refute Pool.Public.researcher?(pool_b, researcher)
      assert [] = Pool.Public.list_researchers(pool_b)
    end

    test "removing from pool B keeps pool A's place and To-do", %{
      pool: pool,
      pool_b: pool_b,
      owner: owner,
      researcher: researcher
    } do
      :ok = Pool.Public.add_researcher(pool, researcher, owner)
      :ok = Pool.Public.add_researcher(pool_b, researcher, owner)

      :ok = Pool.Public.remove_researcher(pool_b, researcher, owner)

      assert Pool.Public.researcher?(pool, researcher)
      key = "#{pool.id}"
      assert [%{key: ^key}] = next_actions(researcher)
    end
  end

  describe "researcher?/2" do
    test "a pool manager isn't on the list until they add themselves", %{pool: pool, owner: owner} do
      refute Pool.Public.researcher?(pool, owner)
      assert [] = Pool.Public.list_researchers(pool)

      :ok = Pool.Public.add_researcher(pool, owner, owner)

      assert Pool.Public.researcher?(pool, owner)
    end

    test "other roles on the pool don't count", %{pool: pool, researcher: researcher} do
      Pool.Public.add_participant!(pool, researcher)
      Mica.Authorization.assign_role(researcher, pool, :owner)

      refute Pool.Public.researcher?(pool, researcher)
      assert [] = Pool.Public.list_researchers(pool)
    end
  end

  describe "researcher?/2 with slug" do
    setup :put_pool_in_org_of_its_slug

    test "a researcher on the list is one", %{pool: pool, owner: owner, researcher: researcher} do
      :ok = Pool.Public.add_researcher(pool, researcher, owner)

      assert Pool.Public.researcher?(:citizens, researcher)
    end

    test "a researcher not on the list isn't one", %{researcher: researcher} do
      refute Pool.Public.researcher?(:citizens, researcher)
    end

    test "a pool that doesn't exist has no one on its list", %{researcher: researcher} do
      refute Pool.Public.researcher?(:unknown_pool, researcher)
    end
  end

  describe "get_by_org_slug/1" do
    setup :put_pool_in_org_of_its_slug

    test "finds the pool with the slug in the organisation with that identifier", %{
      pool: %{id: pool_id}
    } do
      assert %Pool.Model{id: ^pool_id} = Pool.Public.get_by_org_slug(:citizens)
    end

    test "doesn't find a pool with the slug in an organisation with another identifier" do
      Factories.insert!(:pool, %{name: "Townsfolk", director: :citizen})

      assert nil == Pool.Public.get_by_org_slug(:townsfolk)
    end

    test "finds nothing when two pools in the organisation have the slug", %{pool: %{org: org}} do
      Factories.insert!(:pool, %{name: "CITIZENS", director: :citizen, org_node: org})

      assert nil == Pool.Public.get_by_org_slug(:citizens)
    end

    test "doesn't find an archived pool", %{pool: pool} do
      pool |> Pool.Model.change(%{archived: true}) |> Repo.update!()

      assert nil == Pool.Public.get_by_org_slug(:citizens)
    end

    test "doesn't find a pool in an archived organisation", %{pool: %{org: org}} do
      {:ok, _} = Systems.Org.Public.archive(org)

      assert nil == Pool.Public.get_by_org_slug(:citizens)
    end

    test "finds the active pool next to an archived one with the slug", %{pool: pool} do
      pool |> Pool.Model.change(%{archived: true}) |> Repo.update!()

      %{id: active_id} =
        Factories.insert!(:pool, %{name: "Citizens", director: :citizen, org_node: pool.org})

      assert %Pool.Model{id: ^active_id} = Pool.Public.get_by_org_slug(:citizens)
    end
  end

  # The pool "Citizens" in the organisation `["citizens"]`, which a slug finds.
  defp put_pool_in_org_of_its_slug(_context) do
    org_node = Factories.build(:org_node, %{identifier: ["citizens"]})
    pool = Factories.insert!(:pool, %{name: "Citizens", director: :citizen, org_node: org_node})
    owner = Factories.insert!(:creator)
    Mica.Authorization.assign_role(owner, pool.org, :owner)

    %{pool: pool, owner: owner}
  end
end
