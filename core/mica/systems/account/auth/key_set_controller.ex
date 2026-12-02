defmodule Systems.Account.Auth.KeySetController do
  @moduledoc "Serves the host's public signing keys at `/.well-known/jwks.json`."
  use MicaWeb, {:controller, [formats: [:json]]}

  alias Systems.Account.Auth.SigningKey

  # Long enough to spare the host, short enough that a party's cache follows a rotation
  # soon; a party that meets an unknown `kid` fetches the set again anyway.
  @max_age 300

  def show(conn, _params) do
    conn
    |> put_resp_header("cache-control", "public, max-age=#{@max_age}")
    |> json(SigningKey.key_set())
  end
end
