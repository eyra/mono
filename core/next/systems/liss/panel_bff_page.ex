defmodule Next.Systems.Liss.PanelBFFPage do
  @moduledoc """
  The `panel` page for `panel=liss`: the LISS panel's title and logo, a link to its
  helpdesk (in a sheet), the questionnaires to start and the finished ones. Empty for
  another panel and for a user without the `liss` profile.
  """
  @behaviour Systems.BFF.Page

  use Gettext, backend: MicaWeb.Gettext

  alias Next.Systems.Liss
  alias Next.Systems.Liss.BFFBlocks
  alias Systems.BFF.Blocks

  @impl true
  def view_model(user, %{panel: "liss"}) do
    if Liss.Public.member?(user), do: {blocks(user), []}, else: {[], []}
  end

  def view_model(_user, _params), do: {[], []}

  defp blocks(user) do
    {available, finished} = Liss.Public.questionnaires(user)

    [
      %Blocks.PageTitle{
        id: "title",
        title: dgettext("eyra-liss", "panel.title"),
        image_url: BFFBlocks.logo()
      },
      %Blocks.Section{
        id: "helpdesk",
        title: dgettext("eyra-liss", "helpdesk.link"),
        to: "/bff/page/helpdesk?panel=liss",
        image_url: "/images/liss/helpdesk.png",
        style: :card,
        present: :sheet
      }
    ] ++ available(available) ++ finished(finished)
  end

  defp available([]) do
    [
      %Blocks.Section{
        id: "available",
        title: dgettext("eyra-liss", "panel.available.title"),
        count: 0,
        body: dgettext("eyra-liss", "questionnaires.none")
      },
      BFFBlocks.empty_image("available-empty")
    ]
  end

  defp available(questionnaires) do
    [
      %Blocks.Section{
        id: "available",
        title: dgettext("eyra-liss", "panel.available.title"),
        count: length(questionnaires),
        body: dgettext("eyra-liss", "questionnaires.ready")
      }
      | Enum.map(questionnaires, &BFFBlocks.available/1)
    ]
  end

  defp finished([]) do
    [
      %Blocks.Section{
        id: "finished",
        title: dgettext("eyra-liss", "panel.finished.title"),
        count: 0,
        body: dgettext("eyra-liss", "panel.finished.none")
      }
    ]
  end

  defp finished(questionnaires) do
    [
      %Blocks.Section{
        id: "finished",
        title: dgettext("eyra-liss", "panel.finished.title"),
        count: length(questionnaires)
      }
      | Enum.map(questionnaires, &BFFBlocks.finished/1)
    ]
  end
end
