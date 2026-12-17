defmodule Systems.Advert.ContentPage do
  @moduledoc """
  The CMS page for Advert tool
  """
  use Systems.Content.Composer, :management_page

  alias Systems.Advert

  @impl true
  def get_authorization_context(params, session, socket) do
    get_model(params, session, socket)
  end

  @impl true
  def get_model(%{"id" => id}, _session, _socket) do
    Advert.Public.get!(String.to_integer(id), Advert.Model.preload_graph(:down))
  end

  @impl true
  def mount(%{"id" => id} = params, _, socket) do
    initial_tab = Map.get(params, "tab")
    tabbar_id = "advert_content/#{id}"

    {
      :ok,
      socket
      |> assign(initial_tab: initial_tab, tabbar_id: tabbar_id)
    }
  end

  # A condition of the license check may have changed (UC-LINK-03 A2).
  @impl true
  def handle_view_model_updated(socket) do
    Systems.License.RefusalView.recheck(socket)
  end

  @impl true
  def render(assigns) do
    ~H"""
      <.management_page
        socket={@socket}
        title={@vm.title}
        tabs={@vm.tabs}
        show_errors={@vm.show_errors}
        breadcrumbs={@vm.breadcrumbs}
        menus={@menus}
        modal={@modal}
        tabbar_id={@tabbar_id}
        initial_tab={@initial_tab}
        actions={@actions}
      />
    """
  end
end
