defmodule Next.Systems.Liss.Profile do
  @moduledoc """
  The `liss` profile, of LISS panel members (`Liss.Switch` gives it at a sign-in through
  Centerdata): on Home, the link to the LISS panel page and the questionnaires to start,
  with the LISS logo.
  """
  @behaviour Systems.Account.Profile
  @behaviour Next.Systems.Profile.Kind

  use Gettext, backend: MicaWeb.Gettext

  alias Next.Systems.Liss
  alias Next.Systems.Liss.BFFBlocks
  alias Systems.BFF.Blocks

  @impl true
  def name, do: Liss.Public.profile()

  @impl true
  def label, do: "LISS"

  @impl true
  def home_part(user) do
    {available, _finished} = Liss.Public.questionnaires(user)

    %{
      link: %Blocks.Section{
        id: "panel/liss",
        title: dgettext("eyra-liss", "panel.title"),
        to: BFFBlocks.panel_path(),
        image_url: BFFBlocks.logo(),
        style: :card
      },
      questionnaires: Enum.map(available, &BFFBlocks.available(&1, logo: true))
    }
  end
end
