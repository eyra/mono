defmodule MicaWeb.Live.Hook.Platform do
  @moduledoc """
  Assigns `platform`, the operating system class of the user agent (`MicaWeb.Platform`).
  Only a root LiveView can read the connect info, so it passes the class on to its nested
  views, for instance in their live context.
  """
  use Frameworks.Concept.LiveHook

  alias MicaWeb.Platform

  @impl true
  def mount(_live_view_module, _params, _session, %{parent_pid: nil} = socket) do
    {:cont,
     assign(socket,
       platform: Platform.classify(Phoenix.LiveView.get_connect_info(socket, :user_agent))
     )}
  end

  def mount(_live_view_module, _params, _session, socket), do: {:cont, socket}
end
