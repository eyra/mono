defmodule Systems.Alliance.Factories do
  @moduledoc "Alliances for tests."

  alias Mica.Repo
  alias Systems.Alliance

  @doc "An Alliance of `org` named `name`, signing in through Centerdata, on a host of its own."
  def insert_alliance(org, name) do
    host = "https://#{String.downcase(name)}#{System.unique_integer([:positive])}.example.org"

    Repo.insert!(%Alliance.Model{
      org: org,
      name: name,
      identity_provider: "centerdata",
      launch_url: "#{host}/launch",
      audience: host,
      issuer: host,
      result_jwks_url: "#{host}/jwks.json"
    })
  end
end
