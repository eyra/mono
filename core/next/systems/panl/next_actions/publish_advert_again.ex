defmodule Next.Systems.Panl.NextActions.PublishAdvertAgain do
  @moduledoc """
  The To-do of an owner whose advert in the Panl pool was taken offline at
  go-live (`Next.Systems.Panl.Public.take_pool_adverts_offline/0`): it says the
  advert is offline and to publish it again, and opens the advert. One per
  advert, keyed by the advert (`key/1`); opening it clears it.
  """
  @behaviour Systems.NextAction.ViewModel
  use Gettext, backend: MicaWeb.Gettext

  @doc "The next-action key of the advert with `advert_id`."
  def key(advert_id), do: to_string(advert_id)

  @doc "The next-action params of the advert with `advert_id` and its promotion."
  def params(advert_id, %{title: title}), do: %{"advert_id" => advert_id, "title" => title}

  @impl Systems.NextAction.ViewModel
  def to_view_model(_count, %{"advert_id" => advert_id} = params) do
    %{
      title: dgettext("eyra-nextaction", "panl.advert_offline.title"),
      description: description(params),
      cta_label: dgettext("eyra-nextaction", "panl.advert_offline.cta"),
      cta_action: %{type: :redirect, to: "/advert/#{advert_id}/content"}
    }
  end

  defp description(%{"title" => title}) when is_binary(title) and title != "",
    do: dgettext("eyra-nextaction", "panl.advert_offline.titled_description", title: title)

  defp description(_params),
    do: dgettext("eyra-nextaction", "panl.advert_offline.description")
end
