defmodule Next.Systems.Panl.PublicTest do
  use Mica.DataCase, async: true
  use Mica, :auth

  alias Mica.Repo
  alias Next.Systems.Panl
  alias Systems.Advert
  alias Systems.NextAction
  alias Systems.Pool

  setup do
    %{panl: Pool.Assembly.get_or_create_panl()}
  end

  describe "take_pool_adverts_offline/0" do
    test "takes an online Panl advert offline and gives each owner a To-do that opens it",
         %{panl: panl} do
      owner = Factories.insert!(:creator)
      co_owner = Factories.insert!(:creator)
      advert = create_advert(owner, panl, :online, "Sleep study")
      give_co_owner(advert, co_owner)

      assert Panl.Public.take_pool_adverts_offline() == %{taken_offline: 1, owners_notified: 2}

      assert %{status: :offline} = Repo.reload!(advert)

      for user <- [owner, co_owner] do
        assert [
                 %{
                   title: "Your advert in Panl is offline",
                   description: ~s(Publish "Sleep study" again to continue.),
                   cta_action: %{type: :redirect, to: to}
                 }
               ] = to_dos(user)

        assert to == "/advert/#{advert.id}/content"
      end
    end

    test "leaves adverts in another pool and Panl adverts that aren't online", %{panl: panl} do
      owner = Factories.insert!(:creator)
      other_pool = Factories.insert!(:pool, %{name: "Other", director: :citizen})
      elsewhere = create_advert(owner, other_pool, :online)

      not_online =
        for status <- [:concept, :offline, :idle], do: create_advert(owner, panl, status)

      assert Panl.Public.take_pool_adverts_offline() == %{taken_offline: 0, owners_notified: 0}

      for advert <- [elsewhere | not_online] do
        assert Repo.reload!(advert).status == advert.status
      end

      assert to_dos(owner) == []
    end

    test "changes nothing the second time", %{panl: panl} do
      owner = Factories.insert!(:creator)
      advert = create_advert(owner, panl, :online)

      assert %{taken_offline: 1, owners_notified: 1} = Panl.Public.take_pool_adverts_offline()
      assert Panl.Public.take_pool_adverts_offline() == %{taken_offline: 0, owners_notified: 0}

      assert %{status: :offline} = Repo.reload!(advert)

      assert %{count: 1} = Repo.get_by!(NextAction.Model, user_id: owner.id)
      assert [%{description: "Publish it again to continue."}] = to_dos(owner)
    end
  end

  defp create_advert(owner, pool, status, title \\ nil) do
    advert = Advert.Factories.create_advert(owner, :accepted)
    advert.submission |> Ecto.Changeset.change(pool_id: pool.id) |> Repo.update!()
    advert.promotion |> Ecto.Changeset.change(title: title) |> Repo.update!()
    {:ok, advert} = Advert.Public.update(advert, %{status: status})
    advert
  end

  # As a co-owner of the advert's project: the owner role on a node above the advert's.
  defp give_co_owner(%{auth_node_id: auth_node_id}, co_owner) do
    project_node = Factories.insert!(:auth_node)

    Repo.get!(Mica.Authorization.Node, auth_node_id)
    |> Ecto.Changeset.change(parent_id: project_node.id)
    |> Repo.update!()

    :ok = auth_module().assign_role(co_owner, project_node.id, :owner)
  end

  defp to_dos(user), do: NextAction.Public.list_next_actions(user)
end
