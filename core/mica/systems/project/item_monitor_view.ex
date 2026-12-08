defmodule Systems.Project.ItemMonitorView do
  use MicaWeb, :live_component_fabric

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <Area.page>
      <Margin.y id={:page_top} />
        <Text.title2><%= dgettext("eyra-project", "monitor.title")  %></Text.title2>
      </Area.page>
    </div>
    """
  end
end
