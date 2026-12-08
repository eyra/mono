defmodule Systems.Support.Form do
  use MicaWeb.LiveForm

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <Area.page>
      <Margin.y id={:page_top} />
        <Text.title2><%= dgettext("eyra-support", "content.form.title")  %></Text.title2>
      </Area.page>
    </div>
    """
  end
end
