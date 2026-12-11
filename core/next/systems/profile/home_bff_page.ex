defmodule Next.Systems.Profile.HomeBFFPage do
  @moduledoc """
  The app's Home in Next, built from the user's profiles. It replaces Mica's
  (`Systems.Home.BFFPage`), which mirrors the web Home; the web Home is unchanged.

  From top to bottom: the hero, the link of each profile that has one (such as the
  LISS panel page), Welkom, and the questionnaires of every profile under "Contribute
  to research", or a line and an illustration when there are none. A user without a
  profile gets a notice that the app is only for the LISS panel for now, under the hero.

  Each profile is a `Next.Systems.Profile.Kind`; its part is its `home_part/1`, in
  `Profile.Public.kinds/0` order. A questionnaire two profiles both list shows once.
  """
  @behaviour Systems.BFF.Page

  use Gettext, backend: MicaWeb.Gettext

  alias Next.Systems.Liss.BFFBlocks
  alias Next.Systems.Profile
  alias Systems.BFF.Blocks

  @impl true
  def view_model(user, _params) do
    parts = Enum.map(Profile.Public.kinds_of(user), fn kind -> kind.home_part(user) end)
    links = for %{link: %Blocks.Section{} = link} <- parts, do: link

    questionnaires =
      parts
      |> Enum.flat_map(fn %{questionnaires: questionnaires} -> questionnaires end)
      |> Enum.uniq_by(fn %{id: id} -> id end)

    {[hero() | links] ++ not_yet(parts) ++ [welcome()] ++ contribute(questionnaires), []}
  end

  defp not_yet([]) do
    [
      %Blocks.NextBestAction{
        id: "not-yet",
        title: dgettext("eyra-liss", "home.not_yet.title"),
        body: dgettext("eyra-liss", "home.not_yet.body")
      }
    ]
  end

  defp not_yet(_parts), do: []

  defp hero,
    do: %Blocks.Image{id: "hero", image_url: "/images/liss/next_hero.png", placement: :hero}

  defp welcome do
    %Blocks.Section{
      id: "welcome",
      title: dgettext("eyra-liss", "home.welcome.title"),
      body: dgettext("eyra-liss", "home.welcome.body")
    }
  end

  defp contribute([]) do
    [
      %Blocks.Section{
        id: "contribute",
        title: dgettext("eyra-liss", "home.contribute.title"),
        body: dgettext("eyra-liss", "questionnaires.none")
      },
      BFFBlocks.empty_image("contribute-empty")
    ]
  end

  defp contribute(questionnaires) do
    [
      %Blocks.Section{
        id: "contribute",
        title: dgettext("eyra-liss", "home.contribute.title"),
        body: dgettext("eyra-liss", "questionnaires.ready")
      }
      | questionnaires
    ]
  end
end
