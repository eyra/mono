defmodule Next.Systems.Liss.HomeBFFPage do
  @moduledoc """
  The app's Home in Next, built from the user's profiles. It replaces Mica's
  (`Systems.Home.BFFPage`), which mirrors the web Home; the web Home is unchanged.

  - With `liss`: the hero with a link to the LISS panel page, Welkom, and the
    questionnaires to start, or a line and an illustration when there are none.
  - Without a profile: the hero, a notice that the app is only for the LISS panel for
    now, Welkom, and the line and illustration.

  A second profile adds its own link under the hero and its own questionnaires.
  """
  @behaviour Systems.BFF.Page

  use Gettext, backend: MicaWeb.Gettext

  alias Next.Systems.Liss
  alias Next.Systems.Liss.BFFBlocks
  alias Systems.BFF.Blocks

  @impl true
  def view_model(user, _params) do
    if Liss.Public.member?(user), do: {liss(user), []}, else: {no_profile(), []}
  end

  defp liss(user) do
    {available, _finished} = Liss.Public.questionnaires(user)

    [
      hero(),
      %Blocks.Section{
        id: "panel/liss",
        title: dgettext("eyra-liss", "panel.title"),
        to: BFFBlocks.panel_path(),
        image_url: BFFBlocks.logo(),
        style: :card
      },
      welcome()
    ] ++ contribute(Enum.map(available, &BFFBlocks.available(&1, logo: true)))
  end

  defp no_profile do
    [
      hero(),
      %Blocks.NextBestAction{
        id: "not-yet",
        title: dgettext("eyra-liss", "home.not_yet.title"),
        body: dgettext("eyra-liss", "home.not_yet.body")
      },
      welcome()
    ] ++ contribute([])
  end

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
