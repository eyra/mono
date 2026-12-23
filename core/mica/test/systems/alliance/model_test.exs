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
    account = Application.get_env(:mica, :account)

    on_exit(fn ->
      Mica.Env.put(Alliance.Model, configured)

      if account,
        do: Application.put_env(:mica, :account, account),
        else: Application.delete_env(:mica, :account)
    end)

    Mica.Env.put(Alliance.Model, allow_http: false)

    Application.put_env(:mica, :account,
      auth_methods: %{
        centerdata: %{satellite: true, provider: %{}},
        email: %{satellite: true}
      }
    )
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

  test "refuses an identity provider that isn't configured" do
    assert :identity_provider in errors(%{identity_provider: "centredata"})
  end

  test "refuses a sign-in method that isn't a provider" do
    assert :identity_provider in errors(%{identity_provider: "email"})
  end

  test "refuses a launch URL longer than its column" do
    long = "https://quest.example.org/" <> String.duplicate("a", 250)
    assert :launch_url in errors(%{launch_url: long})
  end

  test "accepts a key of lowercase letters, digits and single dashes, and no key" do
    assert errors(%{key: "eyra-reference"}) == []
    assert errors(%{key: "centerdata-quest2"}) == []
    assert errors(%{key: nil}) == []
  end

  test "refuses any other key" do
    for key <- [
          "Eyra-Reference",
          "eyra_reference",
          "eyra--reference",
          "-eyra",
          "eyra-",
          "eyra reference"
        ] do
      assert :key in errors(%{key: key}), key
    end
  end
end
