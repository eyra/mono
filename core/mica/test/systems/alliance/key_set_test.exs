defmodule Systems.Alliance.KeySetTest do
  # Not async: a test changes the fetch's deadline
  use ExUnit.Case, async: false

  alias Systems.Account.Auth.SigningKey
  alias Systems.Alliance

  defp jwk, do: SigningKey.generate().public_jwk

  defp alliance(bypass),
    do: %Alliance.Model{
      id: System.unique_integer([:positive]),
      result_jwks_url: "http://localhost:#{bypass.port}/jwks.json"
    }

  defp serve(bypass, keys, counter, opts \\ []) do
    Bypass.expect(bypass, "GET", "/jwks.json", fn conn ->
      Process.sleep(Keyword.get(opts, :delay, 0))
      Agent.update(counter, &(&1 + 1))
      Plug.Conn.resp(conn, 200, Jason.encode!(%{"keys" => keys}))
    end)
  end

  # A background refresh ends after the call that started it
  defp await_fetches(counter, count, waits \\ 50) do
    if Agent.get(counter, & &1) < count and waits > 0 do
      Process.sleep(50)
      await_fetches(counter, count, waits - 1)
    end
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
    cache_aged(alliance, [jwk], 120)
    Bypass.expect_once(bypass, "GET", "/jwks.json", &Plug.Conn.resp(&1, 500, ""))

    assert :error = Alliance.KeySet.key(alliance, "unknown")
    assert {:ok, ^jwk} = Alliance.KeySet.key(alliance, kid)
  end

  test "uses a known key at once while it refreshes an expired set", %{
    bypass: bypass,
    counter: counter
  } do
    %{"kid" => kid} = jwk = jwk()
    alliance = alliance(bypass)
    cache_aged(alliance, [jwk], 400)
    serve(bypass, [jwk], counter, delay: 1_000)

    {elapsed_us, result} = :timer.tc(fn -> Alliance.KeySet.key(alliance, kid) end)

    assert {:ok, ^jwk} = result
    assert elapsed_us < 500_000
    await_fetches(counter, 1)
  end

  test "gives everyone waiting for an unknown kid the fetch's outcome as soon as it ends", %{
    bypass: bypass,
    counter: counter
  } do
    %{"kid" => kid} = jwk = jwk()
    alliance = alliance(bypass)
    cache_aged(alliance, [jwk()], 120)
    serve(bypass, [jwk], counter, delay: 1_000)

    waits =
      1..10
      |> Enum.map(fn _ ->
        Process.sleep(20)
        Task.async(fn -> :timer.tc(fn -> Alliance.KeySet.key(alliance, kid) end) end)
      end)
      |> Task.await_many(5_000)

    assert Enum.all?(waits, &match?({_elapsed_us, {:ok, ^jwk}}, &1))
    assert Enum.all?(waits, fn {elapsed_us, _result} -> elapsed_us < 1_400_000 end)
    assert Agent.get(counter, & &1) == 1
  end

  test "follows a redirect to the set", %{bypass: bypass, counter: counter} do
    %{"kid" => kid} = jwk = jwk()

    Bypass.expect_once(bypass, "GET", "/jwks.json", fn conn ->
      conn |> Plug.Conn.put_resp_header("location", "/keys/jwks.json") |> Plug.Conn.resp(302, "")
    end)

    Bypass.expect_once(bypass, "GET", "/keys/jwks.json", fn conn ->
      Agent.update(counter, &(&1 + 1))
      Plug.Conn.resp(conn, 200, Jason.encode!(%{"keys" => [jwk]}))
    end)

    assert {:ok, ^jwk} = Alliance.KeySet.key(alliance(bypass), kid)
  end

  test "follows a redirect to its own host in other letters", %{bypass: bypass} do
    %{"kid" => kid} = jwk = jwk()

    Bypass.expect_once(bypass, "GET", "/jwks.json", fn conn ->
      conn
      |> Plug.Conn.put_resp_header("location", "http://LocalHost:#{bypass.port}/keys/jwks.json")
      |> Plug.Conn.resp(302, "")
    end)

    Bypass.expect_once(bypass, "GET", "/keys/jwks.json", fn conn ->
      Plug.Conn.resp(conn, 200, Jason.encode!(%{"keys" => [jwk]}))
    end)

    assert {:ok, ^jwk} = Alliance.KeySet.key(alliance(bypass), kid)
  end

  test "doesn't follow a redirect to another host, and logs it", %{bypass: bypass} do
    Bypass.expect_once(bypass, "GET", "/jwks.json", fn conn ->
      conn
      |> Plug.Conn.put_resp_header("location", "http://127.0.0.1:#{bypass.port}/keys/jwks.json")
      |> Plug.Conn.resp(302, "")
    end)

    log =
      ExUnit.CaptureLog.capture_log(fn ->
        assert :error = Alliance.KeySet.key(alliance(bypass), "any")
      end)

    assert log =~ "didn't follow a key-set redirect from localhost to another host, 127.0.0.1"
  end

  test "doesn't follow a redirect to a URL an Alliance may not have", %{bypass: bypass} do
    Bypass.expect_once(bypass, "GET", "/jwks.json", fn conn ->
      conn
      |> Plug.Conn.put_resp_header("location", "ftp://keys.example.org/jwks.json")
      |> Plug.Conn.resp(302, "")
    end)

    assert :error = Alliance.KeySet.key(alliance(bypass), "any")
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

  test "still uses a kept set within its 10 minutes of grace while fetches fail", %{
    bypass: bypass
  } do
    %{"kid" => kid} = jwk = jwk()
    alliance = alliance(bypass)
    cache_aged(alliance, [jwk], 120)
    Bypass.stub(bypass, "GET", "/jwks.json", &Plug.Conn.resp(&1, 500, ""))

    assert {:ok, ^jwk} = Alliance.KeySet.key(alliance, kid)
  end

  test "stops using a set fetched more than 15 minutes ago, however the fetches fail", %{
    bypass: bypass
  } do
    %{"kid" => kid} = jwk = jwk()
    alliance = alliance(bypass)
    cache_aged(alliance, [jwk], 15 * 60 + 1)
    Bypass.stub(bypass, "GET", "/jwks.json", &Plug.Conn.resp(&1, 500, ""))

    assert :error = Alliance.KeySet.key(alliance, kid)
  end

  test "gives up on a fetch that takes longer than its deadline in all" do
    on_exit(fn -> Application.delete_env(:mica, Alliance.KeySet) end)
    Mica.Env.put(Alliance.KeySet, deadline_ms: 300)
    port = dripping_server()

    alliance = %Alliance.Model{
      id: System.unique_integer([:positive]),
      result_jwks_url: "http://localhost:#{port}/jwks.json"
    }

    {elapsed_us, result} = :timer.tc(fn -> Alliance.KeySet.key(alliance, "any") end)

    assert result == :error
    assert elapsed_us < 2_000_000
  end

  # A server that sends its headers and then one byte of its body every 100 ms: each wait
  # for data is short, so only a deadline on the whole fetch ends it
  defp dripping_server do
    {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, reuseaddr: true])
    {:ok, port} = :inet.port(listen)

    spawn_link(fn ->
      {:ok, socket} = :gen_tcp.accept(listen)
      {:ok, _request} = :gen_tcp.recv(socket, 0)
      :gen_tcp.send(socket, "HTTP/1.1 200 OK\r\ncontent-length: 100000\r\n\r\n")
      drip(socket)
    end)

    port
  end

  defp drip(socket) do
    Process.sleep(100)
    if :gen_tcp.send(socket, "{") == :ok, do: drip(socket)
  end
end
