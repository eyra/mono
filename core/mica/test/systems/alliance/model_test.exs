defmodule Systems.Alliance.ModelTest do
  # Not async: the tests change whether http URLs are allowed.
  use ExUnit.Case, async: false

  alias Systems.Alliance

  @attrs %{
    name: "Quest",
    identity_provider: "centerdata",
    launch_url: "https://quest.example.org/launch",
    audience: "https://quest.example.org",
    issuer: "https://quest.example.org",
    result_jwks_url: "https://quest.example.org/jwks.json"
  }

  setup do
    configured = Mica.Env.get(Alliance.Model)
    on_exit(fn -> Mica.Env.put(Alliance.Model, configured) end)
    Mica.Env.put(Alliance.Model, allow_http: false)
  end

  defp errors(attrs) do
    %Alliance.Model{}
    |> Alliance.Model.changeset(Map.merge(@attrs, attrs))
    |> Map.get(:errors)
    |> Keyword.keys()
  end

  test "accepts https launch and key set URLs" do
    assert errors(%{}) == []
  end

  test "refuses an http launch URL" do
    assert :launch_url in errors(%{launch_url: "http://quest.example.org/launch"})
  end

  test "refuses an http key set URL" do
    assert :result_jwks_url in errors(%{result_jwks_url: "http://quest.example.org/jwks.json"})
  end

  test "accepts http where the config allows it, as in development" do
    Mica.Env.put(Alliance.Model, allow_http: true)

    assert errors(%{launch_url: "http://localhost:4100/launch"}) == []
  end
end
