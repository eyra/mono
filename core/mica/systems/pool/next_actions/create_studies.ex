defmodule Systems.Pool.NextActions.CreateStudies do
  @moduledoc """
  The To-do that tells a researcher they are on a pool's researcher list and can
  now create studies in that pool. Created when the pool manager adds them
  (`Pool.Public.add_researcher/3`), cleared when they are removed
  (`Pool.Public.remove_researcher/3`), keyed by the pool's id.
  """
  @behaviour Systems.NextAction.ViewModel
  use MicaWeb, :verified_routes
  use Gettext, backend: MicaWeb.Gettext

  @impl Systems.NextAction.ViewModel
  def to_view_model(_count, %{"pool_name" => pool_name}) do
    %{
      title: dgettext("eyra-nextaction", "pool.create_studies.title", pool: pool_name),
      description:
        dgettext("eyra-nextaction", "pool.create_studies.description", pool: pool_name),
      cta_label: dgettext("eyra-nextaction", "pool.create_studies.cta"),
      cta_action: %{type: :redirect, to: ~m"/project"}
    }
  end
end
