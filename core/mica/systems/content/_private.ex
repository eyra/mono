defmodule Systems.Content.Private do
  def get_backend do
    Mica.Env.fetch!(:content)
    |> Access.fetch!(:backend)
  end
end
