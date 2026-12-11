defmodule Next.Systems.Profile.EyraProfile do
  @moduledoc """
  The `eyra` profile, of Eyra's own accounts (an @eyra.co address, `Profile.Public`):
  Home shows the studies the user takes part in, as for a LISS member, without a panel
  to link to. So Eyra can test the app's Home without a Centerdata account.
  """
  @behaviour Systems.Account.Profile
  @behaviour Next.Systems.Profile.Kind

  alias Next.Systems.Liss

  @impl true
  def name, do: "eyra"

  @impl true
  def label, do: "Eyra"

  # ponytail: the same studies as a LISS member's (every published one the user takes part
  # in); give it its own query once Eyra's Home needs other studies.
  @impl true
  def home_part(user) do
    {available, _finished} = Liss.Public.questionnaires(user)
    %{link: nil, questionnaires: Enum.map(available, &Liss.BFFBlocks.available/1)}
  end
end
