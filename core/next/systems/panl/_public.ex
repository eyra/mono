defmodule Next.Systems.Panl.Public do
  @moduledoc """
  Operations on the Panl pool that are run by hand from a release.
  """
  use Mica, :auth

  alias Ecto.Multi
  alias Mica.Repo
  alias Next.Systems.Panl.NextActions.PublishAdvertAgain
  alias Systems.Advert
  alias Systems.NextAction
  alias Systems.Pool

  @doc """
  Takes every online advert in the Panl pool offline, as its owner's Take
  offline button does, and gives each owner a To-do to publish it again
  (`PublishAdvertAgain`). Publishing again goes through the checks of
  `:advert_online` (UC-LINK-03). Run once when `:panl_post_launch` is switched
  on in production:

      bin/core rpc "IO.inspect(Next.Systems.Panl.Public.take_pool_adverts_offline())"

  Adverts in other pools and adverts that aren't online stay as they are, so
  running it again right after changes nothing. Run it only at go-live: once
  owners have published their adverts again, a run takes those offline again.
  Each advert goes offline together with its owners' To-dos or not at all.
  Returns how many adverts went offline and how many owners got a To-do.
  """
  def take_pool_adverts_offline do
    owner_ids =
      case Pool.Public.get_panl() do
        nil ->
          []

        pool ->
          pool
          |> Advert.Public.list_by_pool_and_status(:online, preload: [:promotion])
          |> Enum.map(&take_offline/1)
      end

    %{
      taken_offline: length(owner_ids),
      owners_notified: owner_ids |> List.flatten() |> Enum.uniq() |> length()
    }
  end

  defp take_offline(%Advert.Model{id: id, promotion: promotion} = advert) do
    {:ok, %{owners: owners}} =
      Multi.new()
      |> Multi.update(:advert, Advert.Public.change(advert, %{status: :offline}))
      |> Multi.run(:owners, fn _repo, %{advert: advert} ->
        owners = auth_module().users_with_inherited_role(advert, :owner)

        Enum.each(owners, fn owner ->
          NextAction.Public.create_next_action(owner, PublishAdvertAgain,
            key: PublishAdvertAgain.key(id),
            params: PublishAdvertAgain.params(id, promotion)
          )
        end)

        {:ok, owners}
      end)
      |> Repo.commit()

    Enum.map(owners, & &1.id)
  end
end
