defmodule Systems.Alliance.System do
  use Mica.System

  def tools, do: [Systems.Alliance.Tool]

  def routes do
    quote do
      require Systems.Alliance.Routes
      Systems.Alliance.Routes.routes()
    end
  end

  def grants do
    [
      {Systems.Alliance.CallbackPage, [:member]}
    ]
  end

  def signal_handlers, do: [Systems.Alliance.Switch]

  def children, do: [Systems.Alliance.KeySet.Fetcher]
end
