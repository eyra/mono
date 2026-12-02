defmodule Systems.Alliance.KeySetTest do
  use ExUnit.Case, async: true

  alias Systems.Account.Auth.SigningKey
  alias Systems.Alliance

  defp jwk, do: SigningKey.generate().public_jwk

  defp alliance(bypass),
    do: %Alliance.Model{
      id: System.unique_integer([:positive]),
      result_jwks_url: "http://localhost:#{bypass.port}/jwks.json"
    }

  defp serve(bypass, keys, counter) do
    Bypass.expect(bypass, "GET", "/jwks.json", fn conn ->
      Agent.update(counter, &(&1 + 1))
      Plug.Conn.resp(conn, 200, Jason.encode!(%{"keys" => keys}))
    end)
  end

  setup do
    {:ok, counter} = Agent.start_link(fn -> 0 end)
    {:ok, bypass: Bypass.open(), counter: counter}
  end

  test "finds a key Eyra stored for the Alliance" do
    %{"kid" => kid} = jwk = jwk()

    assert {:ok, ^jwk} =
             Alliance.KeySet.key(%Alliance.Model{result_jwks: %{"keys" => [jwk]}}, kid)
  end

  test "doesn't find a kid that isn't stored" do
    assert :error =
             Alliance.KeySet.key(%Alliance.Model{result_jwks: %{"keys" => [jwk()]}}, "other")
  end

  test "finds a key in the set the Alliance publishes", %{bypass: bypass, counter: counter} do
    %{"kid" => kid} = jwk = jwk()
    serve(bypass, [jwk], counter)

    assert {:ok, ^jwk} = Alliance.KeySet.key(alliance(bypass), kid)
  end

  test "keeps a published set instead of fetching it for every result", %{
    bypass: bypass,
    counter: counter
  } do
    %{"kid" => kid} = jwk = jwk()
    serve(bypass, [jwk], counter)
    alliance = alliance(bypass)

    {:ok, _} = Alliance.KeySet.key(alliance, kid)
    {:ok, _} = Alliance.KeySet.key(alliance, kid)

    assert Agent.get(counter, & &1) == 1
  end

  test "doesn't fetch the set again for an unknown kid right after fetching it", %{
    bypass: bypass,
    counter: counter
  } do
    serve(bypass, [jwk()], counter)
    alliance = alliance(bypass)

    assert :error = Alliance.KeySet.key(alliance, "unknown")
    assert :error = Alliance.KeySet.key(alliance, "unknown")
    assert Agent.get(counter, & &1) == 1
  end

  # As if the set was fetched and last tried `seconds` ago
  defp cache_aged(alliance, keys, seconds) do
    at = System.monotonic_time(:second) - seconds

    :persistent_term.put(
      Alliance.KeySet.cache_key(alliance.id, alliance.result_jwks_url),
      %{keys: keys, fetched_at: at, attempted_at: at}
    )
  end

  test "keeps the last good keys when a refresh fails", %{bypass: bypass} do
    %{"kid" => kid} = jwk = jwk()
    alliance = alliance(bypass)
    cache_aged(alliance, [jwk], 400)
    Bypass.expect(bypass, "GET", "/jwks.json", &Plug.Conn.resp(&1, 500, ""))

    assert {:ok, ^jwk} = Alliance.KeySet.key(alliance, kid)
  end

  test "many tokens with an unknown kid at once fetch the set once", %{
    bypass: bypass,
    counter: counter
  } do
    alliance = alliance(bypass)
    cache_aged(alliance, [jwk()], 120)
    serve(bypass, [jwk()], counter)

    1..10
    |> Task.async_stream(fn _ -> Alliance.KeySet.key(alliance, "unknown") end)
    |> Stream.run()

    assert Agent.get(counter, & &1) == 1
  end

  test "finds nothing when the Alliance's set can't be fetched", %{bypass: bypass} do
    Bypass.expect(bypass, "GET", "/jwks.json", &Plug.Conn.resp(&1, 500, ""))

    assert :error = Alliance.KeySet.key(alliance(bypass), "any")
  end
end
