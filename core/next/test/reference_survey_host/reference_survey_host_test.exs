defmodule Next.ReferenceSurveyHostTest do
  @moduledoc """
  The reference survey host's own checks: the launch token rules of contract §3.3 and its
  sign-in (interface 2). Next's key set and webhook are a Bypass here; the end-to-end run
  against Next is `NextWeb.Features.ReferenceSurveyHostTest`.
  """
  # Not async: the tests change Next's signing keys
  use ExUnit.Case, async: false

  alias Next.ReferenceSurveyHost
  alias Next.ReferenceSurveyHost.JWT
  alias Systems.Account.Auth.SigningKey

  @launch_typ "questionnaire-launch+jwt"

  setup do
    configured = Mica.Env.get(SigningKey)
    on_exit(fn -> Mica.Env.put(SigningKey, configured) end)
    Mica.Env.put(SigningKey, keys: [SigningKey.generate().private_key_pem])

    next = Bypass.open()
    next_issuer = "http://localhost:#{next.port}"
    {:ok, key_set_fetches} = Agent.start_link(fn -> 0 end)

    Bypass.stub(next, "GET", "/.well-known/jwks.json", fn conn ->
      Agent.update(key_set_fetches, &(&1 + 1))

      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.send_resp(200, Jason.encode!(SigningKey.key_set()))
    end)

    {:ok, host} =
      ReferenceSurveyHost.start(
        next_issuer: next_issuer,
        client_id: "next",
        client_secret: "secret",
        redirect_uri: next_issuer <> "/auth/callback",
        closed: ["closed"],
        retry_for: 0
      )

    on_exit(fn -> ReferenceSurveyHost.stop(host) end)

    {:ok, host: host, next: next, next_issuer: next_issuer, key_set_fetches: key_set_fetches}
  end

  defp launch_claims(%{url: audience, next_issuer: next_issuer}, overrides \\ %{}) do
    now = System.os_time(:second)

    Map.merge(
      %{
        "iss" => next_issuer,
        "aud" => audience,
        "sub" => "12345",
        "questionnaire_id" => "q1",
        "return_url" => next_issuer <> "/alliance/return",
        "jti" => JWT.random_id(),
        "iat" => now,
        "exp" => now + 60
      },
      overrides
    )
  end

  defp launch_token(host, overrides \\ %{}) do
    {:ok, token} = SigningKey.sign(launch_claims(host, overrides), typ: @launch_typ)
    token
  end

  defp launch(%{url: url}, token),
    do: get(url <> "/launch?" <> URI.encode_query(%{"launch_token" => token}))

  defp get(url) do
    {:ok, {{_, status, _}, headers, body}} =
      :httpc.request(:get, {String.to_charlist(url), []}, [autoredirect: false],
        body_format: :binary
      )

    {status, Map.new(headers, fn {k, v} -> {to_string(k), to_string(v)} end), body}
  end

  defp post_form(url, form) do
    request =
      {String.to_charlist(url), [], ~c"application/x-www-form-urlencoded", URI.encode_query(form)}

    {:ok, {{_, status, _}, headers, body}} =
      :httpc.request(:post, request, [autoredirect: false], body_format: :binary)

    {status, Map.new(headers, fn {k, v} -> {to_string(k), to_string(v)} end), body}
  end

  defp key_set_fetches(agent), do: Agent.get(agent, & &1)

  describe "a launch" do
    test "with a valid token opens the questionnaire without the token in the URL", %{host: host} do
      assert {303, %{"location" => "/questionnaire/" <> _ = location}, _} =
               launch(host, launch_token(host))

      assert {200, %{"referrer-policy" => "no-referrer"}, body} = get(host.url <> location)
      assert body =~ "host-questionnaire"
    end

    test "with a token used before is refused", %{host: host} do
      token = launch_token(host)
      assert {303, _, _} = launch(host, token)
      assert {400, headers, _} = launch(host, token)
      refute Map.has_key?(headers, "location")
    end

    test "for another audience or from another issuer is refused", %{host: host} do
      assert {400, _, _} = launch(host, launch_token(host, %{"aud" => "https://other.example"}))
      assert {400, _, _} = launch(host, launch_token(host, %{"iss" => "https://other.example"}))
    end

    test "with an expired token is refused, after 30 seconds of clock skew", %{host: host} do
      now = System.os_time(:second)
      assert {303, _, _} = launch(host, launch_token(host, %{"exp" => now - 20}))
      assert {400, _, _} = launch(host, launch_token(host, %{"exp" => now - 40}))
    end

    test "with another token type, no algorithm or a shared-secret algorithm is refused", %{
      host: host
    } do
      {:ok, wrong_typ} = SigningKey.sign(launch_claims(host), typ: "JWT")
      assert {400, _, _} = launch(host, wrong_typ)

      [_header, claims, signature] = host |> launch_token() |> String.split(".")
      [%{"kid" => kid}] = SigningKey.key_set()["keys"]

      for alg <- ["none", "HS256"] do
        header = b64(Jason.encode!(%{"alg" => alg, "kid" => kid, "typ" => @launch_typ}))
        assert {400, _, _} = launch(host, Enum.join([header, claims, signature], "."))
      end
    end

    test "with a signature that doesn't match is refused", %{host: host} do
      [header, _claims, signature] = host |> launch_token() |> String.split(".")
      other_claims = b64(Jason.encode!(launch_claims(host, %{"sub" => "someone-else"})))
      assert {400, _, _} = launch(host, Enum.join([header, other_claims, signature], "."))
    end

    test "with an unknown key fetches Next's key set again at most once a minute", %{
      host: host,
      key_set_fetches: fetches
    } do
      assert {303, _, _} = launch(host, launch_token(host))
      assert key_set_fetches(fetches) == 1

      Mica.Env.put(SigningKey, keys: [SigningKey.generate().private_key_pem])
      assert {400, _, _} = launch(host, launch_token(host))
      assert {400, _, _} = launch(host, launch_token(host))
      assert key_set_fetches(fetches) == 1
    end

    test "of a closed questionnaire returns unavailable, by webhook and redirect", %{
      host: host,
      next: next,
      next_issuer: next_issuer
    } do
      parent = self()

      Bypass.expect_once(next, "POST", "/api/alliance/results", fn conn ->
        {:ok, token, conn} = Plug.Conn.read_body(conn)
        send(parent, {:webhook, Plug.Conn.get_req_header(conn, "content-type"), token})
        Plug.Conn.send_resp(conn, 204, "")
      end)

      %{"jti" => launch_id} = claims = launch_claims(host, %{"questionnaire_id" => "closed"})
      {:ok, token} = SigningKey.sign(claims, typ: @launch_typ)

      assert {303, %{"location" => location}, _} = launch(host, token)
      return_prefix = "#{next_issuer}/alliance/return?result="
      assert String.starts_with?(location, return_prefix)
      returned = String.replace_prefix(location, return_prefix, "")
      assert_received {:webhook, ["application/jwt"], posted}

      [jwk] = ReferenceSurveyHost.key_set(host)["keys"]

      for result <- [URI.decode_www_form(returned), posted] do
        assert {:ok, %{"typ" => "questionnaire-result+jwt"}} =
                 JWT.header(result, "questionnaire-result+jwt")

        assert {:ok,
                %{
                  "iss" => issuer,
                  "aud" => ^next_issuer,
                  "sub" => "12345",
                  "questionnaire_id" => "closed",
                  "launch" => ^launch_id,
                  "status" => "unavailable",
                  "reason" => "closed"
                }} = JWT.verify(result, jwk)

        assert issuer == host.url
      end

      assert [%{status: "unavailable", reason: "closed", response: 204}] =
               ReferenceSurveyHost.deliveries(host)
    end
  end

  describe "the sign-in" do
    test "gives Next an ID token with the member's sub and a verified email", %{host: host} do
      verifier = JWT.random_id()
      assert {200, _, body} = token_request(host, code(host, verifier), verifier)
      %{"id_token" => id_token} = Jason.decode!(body)
      [jwk] = ReferenceSurveyHost.key_set(host)["keys"]

      assert {:ok,
              %{
                "iss" => issuer,
                "aud" => "next",
                "sub" => "member-1",
                "email" => "jan@example.org",
                "email_verified" => true,
                "nonce" => "nonce-1"
              }} = JWT.verify(id_token, jwk)

      assert issuer == host.url
    end

    test "refuses a code with the wrong PKCE verifier, a wrong secret, or used twice", %{
      host: host
    } do
      verifier = JWT.random_id()

      assert {400, _, _} = token_request(host, code(host, verifier), "wrong-verifier")
      assert {401, _, _} = token_request(host, code(host, verifier), verifier, "wrong")

      code = code(host, verifier)
      assert {200, _, _} = token_request(host, code, verifier)
      assert {400, _, _} = token_request(host, code, verifier)
    end

    test "never redirects to an unregistered redirect URI", %{host: host} do
      params = %{authorize_params(host, "v") | "redirect_uri" => "https://evil.example/callback"}

      assert {400, headers, _} = get(host.url <> "/authorize?" <> URI.encode_query(params))
      refute Map.has_key?(headers, "location")
    end
  end

  defp authorize_params(%{client_id: client_id, redirect_uri: redirect_uri}, verifier) do
    %{
      "response_type" => "code",
      "client_id" => client_id,
      "redirect_uri" => redirect_uri,
      "scope" => "openid email",
      "state" => "state-1",
      "nonce" => "nonce-1",
      "code_challenge" => :sha256 |> :crypto.hash(verifier) |> b64(),
      "code_challenge_method" => "S256"
    }
  end

  defp code(host, verifier) do
    {200, _, page} =
      get(host.url <> "/authorize?" <> URI.encode_query(authorize_params(host, verifier)))

    [_, request] = Regex.run(~r/name="request" value="([^"]+)"/, page)

    {303, %{"location" => location}, _} =
      post_form(host.url <> "/authorize", %{
        "request" => request,
        "sub" => "member-1",
        "email" => "jan@example.org"
      })

    assert String.starts_with?(location, host.redirect_uri <> "?")

    %{"code" => code, "state" => "state-1"} =
      location |> URI.parse() |> Map.get(:query) |> URI.decode_query()

    code
  end

  defp token_request(host, code, verifier, secret \\ "secret") do
    post_form(host.url <> "/token", %{
      "grant_type" => "authorization_code",
      "code" => code,
      "redirect_uri" => host.redirect_uri,
      "client_id" => "next",
      "client_secret" => secret,
      "code_verifier" => verifier
    })
  end

  defp b64(binary), do: Base.url_encode64(binary, padding: false)
end
