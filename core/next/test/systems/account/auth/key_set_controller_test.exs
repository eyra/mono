defmodule Next.Systems.Account.Auth.KeySetControllerTest do
  # Not async: the tests change the app's signing keys.
  use NextWeb.ConnCase, async: false

  alias Systems.Account.Auth.SigningKey

  @config SigningKey

  setup do
    configured = Mica.Env.get(@config)
    on_exit(fn -> Mica.Env.put(@config, configured) end)

    current = SigningKey.generate()
    previous = SigningKey.generate()
    Mica.Env.put(@config, keys: [current.private_key_pem, previous.private_key_pem])

    {:ok, current: current, previous: previous}
  end

  test "serves the public keys as a JWK Set, without a session", %{
    conn: conn,
    current: current,
    previous: previous
  } do
    conn = get(conn, "/.well-known/jwks.json")

    assert ["application/json" <> _] = get_resp_header(conn, "content-type")
    assert get_resp_header(conn, "set-cookie") == []
    assert json_response(conn, 200) == %{"keys" => [current.public_jwk, previous.public_jwk]}
  end

  test "lets parties cache the key set for five minutes", %{conn: conn} do
    conn = get(conn, "/.well-known/jwks.json")

    assert get_resp_header(conn, "cache-control") == ["public, max-age=300"]
  end

  test "never serves a private key", %{conn: conn, current: current} do
    body = conn |> get("/.well-known/jwks.json") |> response(200)

    refute body =~ ~s("d")
    refute body =~ "PRIVATE KEY"
    refute body =~ String.slice(current.private_key_pem, 40, 20)
  end

  test "serves an empty key set without keys", %{conn: conn} do
    Mica.Env.put(@config, keys: [])

    assert conn |> get("/.well-known/jwks.json") |> json_response(200) == %{"keys" => []}
  end
end
