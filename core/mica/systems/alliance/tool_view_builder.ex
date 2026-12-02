defmodule Systems.Alliance.ToolViewBuilder do
  use Gettext, backend: MicaWeb.Gettext

  alias Systems.Alliance

  @doc """
  Builds view model for Alliance tool view.

  Alliance is an abstract concept of an external platform. It only knows
  about url, title, and description - all provided via LiveContext.

  ## Parameters
  - tool: The Alliance tool model; with an Alliance, Start is a plain link
  - assigns: Contains title, description, and url from LiveContext
  """
  def view_model(tool, %{title: title, description: description, url: url}) do
    %{
      title: title,
      description: description,
      url: url,
      button: build_button(url, tool)
    }
  end

  # A task at an Alliance is a plain link: the click itself goes to Next's launch route,
  # once, without the `start_tool` event opening it a second time
  defp build_button(url, %Alliance.ToolModel{alliance_id: alliance_id})
       when not is_nil(alliance_id) do
    %{
      action: %{type: :http_get, to: url, target: "_self"},
      face: %{type: :primary, label: dgettext("eyra-alliance", "tool.button")}
    }
  end

  defp build_button(url, _tool) do
    %{
      action: %{
        type: :http_get,
        to: url,
        target: "_self",
        phx_event: "start_tool"
      },
      face: %{
        type: :primary,
        label: dgettext("eyra-alliance", "tool.button")
      }
    }
  end
end
