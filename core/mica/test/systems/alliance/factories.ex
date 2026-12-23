defmodule Systems.Alliance.Factories do
  @moduledoc "Alliances for tests."

  alias Mica.Repo
  alias Systems.Alliance

  @doc """
  An Alliance of `org` named `name`, signing in through Centerdata, on a host of its own;
  `attrs` override its fields, such as the `key` a template's block names it by.
  """
  def insert_alliance(org, name, attrs \\ %{}) do
    host = "https://#{String.downcase(name)}#{System.unique_integer([:positive])}.example.org"

    %Alliance.Model{
      org: org,
      name: name,
      identity_provider: "centerdata",
      launch_url: "#{host}/launch",
      audience: host,
      issuer: host,
      result_jwks_url: "#{host}/jwks.json"
    }
    |> struct!(attrs)
    |> Repo.insert!()
  end
end
