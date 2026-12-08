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
    {:ok, key_set_down} = Agent.start_link(fn -> false end)

    Bypass.stub(next, "GET", "/.well-known/jwks.json", fn conn ->
      Agent.update(key_set_fetches, &(&1 + 1))

      if Agent.get(key_set_down, & &1) do
        Plug.Conn.send_resp(conn, 500, "")
      else
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(200, Jason.encode!(SigningKey.key_set()))
      end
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

    {:ok,
     host: host,
     next: next,
     next_issuer: next_issuer,
     key_set_fetches: key_set_fetches,
     key_set_down: key_set_down}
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

  defp get(url, headers \\ []) do
    {:ok, {{_, status, _}, headers, body}} =
      :httpc.request(:get, {String.to_charlist(url), headers}, [autoredirect: false],
        body_format: :binary
      )

    {status, Map.new(headers, fn {k, v} -> {to_string(k), to_string(v)} end), body}
  end

  defp post_form(url, form, headers \\ []) do
    request =
      {String.to_charlist(url), headers, ~c"application/x-www-form-urlencoded",
       URI.encode_query(form)}

    {:ok, {{_, status, _}, headers, body}} =
      :httpc.request(:post, request, [autoredirect: false], body_format: :binary)

    {status, Map.new(headers, fn {k, v} -> {to_string(k), to_string(v)} end), body}
  end

  defp key_set_fetches(agent), do: Agent.get(agent, & &1)

  # The questionnaire's cookie from a launch's response, as the browser sends it back
  defp cookie(%{"set-cookie" => set_cookie}) do
    [pair | _attributes] = String.split(set_cookie, ";")
    [{~c"cookie", String.to_charlist(pair)}]
  end

  # Opens a launched questionnaire and answers it, as the launching browser
  defp answer(%{url: url}, launch_response, action) do
    {303, %{"location" => location} = headers, _} = launch_response
    post_form(url <> location, %{"action" => action}, cookie(headers))
  end

  describe "a launch" do
    test "with a valid token opens the questionnaire without the token in the URL", %{host: host} do
      assert {303, %{"location" => "/questionnaire/" <> _ = location} = headers, _} =
               launch(host, launch_token(host))

      assert {200, %{"referrer-policy" => "no-referrer"}, body} =
               get(host.url <> location, cookie(headers))

      assert body =~ "host-questionnaire"
    end

    test "binds the questionnaire to the launching browser with an HttpOnly, SameSite cookie",
         %{host: host} do
      assert {303, %{"location" => location, "set-cookie" => set_cookie}, _} =
               launch(host, launch_token(host))

      assert set_cookie =~ "path=#{location}"
      assert set_cookie =~ "HttpOnly"
      assert set_cookie =~ "SameSite=Lax"
    end

    test "refuses to show or answer the questionnaire without the launching browser's cookie",
         %{host: host, next: next} do
      Bypass.stub(next, "POST", "/api/alliance/results", &Plug.Conn.send_resp(&1, 204, ""))
      {303, %{"location" => location} = headers, _} = response = launch(host, launch_token(host))

      assert {403, _, _} = get(host.url <> location)

      for action <- ["complete", "stop", "screenout"] do
        assert {403, _, _} = post_form(host.url <> location, %{"action" => action})
      end

      assert {403, _, _} =
               post_form(host.url <> location, %{"action" => "complete"}, [
                 {~c"cookie", ~c"questionnaire_session=someone-elses"}
               ])

      assert {303, %{"location" => _return}, _} = answer(host, response, "complete")
      assert {404, _, _} = get(host.url <> location, cookie(headers))
    end

    test "of ten at once fetch Next's key set once, and all go through", %{
      host: host,
      key_set_fetches: fetches
    } do
      responses =
        1..10
        |> Enum.map(fn _ -> launch_token(host) end)
        |> Task.async_stream(&launch(host, &1), max_concurrency: 10)
        |> Enum.map(fn {:ok, response} -> response end)

      assert Enum.all?(responses, &match?({303, _, _}, &1))
      assert key_set_fetches(fetches) == 1
    end

    test "uses Next's keys within 15 minutes of their last fetch while it fails", %{
      host: host,
      key_set_down: down
    } do
      assert {303, _, _} = launch(host, launch_token(host))
      age_next_keys(host, 6 * 60)
      Agent.update(down, fn _ -> true end)

      assert {303, _, _} = launch(host, launch_token(host))
    end

    test "stops using Next's keys 15 minutes after their last fetch while it fails", %{
      host: host,
      key_set_down: down
    } do
      assert {303, _, _} = launch(host, launch_token(host))
      age_next_keys(host, 15 * 60 + 1)
      Agent.update(down, fn _ -> true end)

      assert {400, _, _} = launch(host, launch_token(host))
    end

    test "of a questionnaire the member already finished here returns completed at once", %{
      host: host,
      next: next,
      next_issuer: next_issuer
    } do
      Bypass.stub(next, "POST", "/api/alliance/results", &Plug.Conn.send_resp(&1, 204, ""))
      {303, _, _} = answer(host, launch(host, launch_token(host)), "complete")

      assert {303, %{"location" => location}, _} = launch(host, launch_token(host))
      assert String.starts_with?(location, next_issuer <> "/alliance/return?result=")

      %{"result" => result} = location |> URI.parse() |> Map.get(:query) |> URI.decode_query()
      [jwk] = ReferenceSurveyHost.key_set(host)["keys"]
      assert {:ok, %{"status" => "completed"}} = JWT.verify(result, jwk)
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

  # As if Next's keys were fetched `seconds` ago, and the last fetch claimed long before
  defp age_next_keys(%{table: table}, seconds) do
    [{:next_keys, keys, _fetched_at}] = :ets.lookup(table, :next_keys)
    now = System.os_time(:second)
    :ets.insert(table, {:next_keys, keys, now - seconds})
    :ets.insert(table, {:next_keys_claim, now - seconds, :done})
  end

  describe "the webhook" do
    test "retries with a new token for every attempt until Next answers 204, then stops", %{
      host: %{url: url},
      next: next,
      next_issuer: next_issuer
    } do
      {:ok, posted} = Agent.start_link(fn -> [] end)

      Bypass.stub(next, "POST", "/api/alliance/results", fn conn ->
        {:ok, token, conn} = Plug.Conn.read_body(conn)
        count = Agent.get_and_update(posted, &{length(&1) + 1, &1 ++ [token]})
        Plug.Conn.send_resp(conn, if(count < 3, do: 500, else: 204), "")
      end)

      {:ok, host} =
        ReferenceSurveyHost.start(
          next_issuer: next_issuer,
          client_id: "next",
          client_secret: "secret",
          redirect_uri: next_issuer <> "/auth/callback",
          closed: ["closed"],
          retry_for: 60,
          first_retry_ms: 50
        )

      on_exit(fn -> ReferenceSurveyHost.stop(host) end)
      refute url == host.url

      assert {303, _, _} = launch(host, launch_token(host, %{"questionnaire_id" => "closed"}))
      await(fn -> length(Agent.get(posted, & &1)) == 3 end)
      Process.sleep(400)

      tokens = Agent.get(posted, & &1)
      assert length(tokens) == 3
      assert tokens |> Enum.uniq() |> length() == 3

      assert [%{response: 500}, %{response: 500}, %{response: 204}] =
               ReferenceSurveyHost.deliveries(host)
    end
  end

  defp await(done?, waits \\ 100) do
    if not done?.() and waits > 0 do
      Process.sleep(20)
      await(done?, waits - 1)
    end
  end

  describe "the sign-in's client authentication" do
    test "refuses a malformed Basic header with 401", %{host: host} do
      request =
        {String.to_charlist(host.url <> "/token"), [{~c"authorization", ~c"Basic not*base64"}],
         ~c"application/x-www-form-urlencoded", "grant_type=authorization_code&code=x"}

      assert {:ok, {{_, 401, _}, _, _}} =
               :httpc.request(:post, request, [autoredirect: false], body_format: :binary)
    end

    test "accepts the client's credentials in a Basic header", %{host: host} do
      verifier = JWT.random_id()
      basic = Base.encode64("next:secret")

      request =
        {String.to_charlist(host.url <> "/token"),
         [{~c"authorization", String.to_charlist("Basic " <> basic)}],
         ~c"application/x-www-form-urlencoded",
         URI.encode_query(%{
           "grant_type" => "authorization_code",
           "code" => code(host, verifier),
           "redirect_uri" => host.redirect_uri,
           "code_verifier" => verifier
         })}

      assert {:ok, {{_, 200, _}, _, _}} =
               :httpc.request(:post, request, [autoredirect: false], body_format: :binary)
    end
  end
end
