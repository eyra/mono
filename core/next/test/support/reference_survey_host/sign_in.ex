defmodule Next.ReferenceSurveyHost.SignIn do
  @moduledoc """
  The panel's sign-in (contract interface 2), as a test sign-in: an OpenID Connect
  provider with discovery, the Authorization Code flow with PKCE (`S256`) and one client,
  Next. Instead of a password, the member types the `sub` and email the ID token carries;
  `email_verified` is always `true`.
  """

  import Plug.Conn

  alias Next.ReferenceSurveyHost
  alias Next.ReferenceSurveyHost.JWT
  alias Next.ReferenceSurveyHost.Page

  @code_lifetime 60
  @request_lifetime 10 * 60
  @id_token_lifetime 5 * 60
  @sub ~r/\A[A-Za-z0-9._-]+\z/

  def configuration(conn, %ReferenceSurveyHost{url: url}) do
    Page.json(conn, 200, %{
      "issuer" => url,
      "authorization_endpoint" => url <> "/authorize",
      "token_endpoint" => url <> "/token",
      "jwks_uri" => url <> "/.well-known/jwks.json",
      "response_types_supported" => ["code"],
      "subject_types_supported" => ["public"],
      "id_token_signing_alg_values_supported" => ["RS256"],
      "code_challenge_methods_supported" => ["S256"],
      "token_endpoint_auth_methods_supported" => ["client_secret_post", "client_secret_basic"],
      "scopes_supported" => ["openid", "email"],
      "claims_supported" => ["sub", "email", "email_verified"]
    })
  end

  @doc "The sign-in page, for an authorization request from Next."
  def authorize(%{query_params: params} = conn, %ReferenceSurveyHost{} = host) do
    case authorization_request(params, host) do
      {:ok, request} ->
        id = JWT.random_id()

        :ok =
          ReferenceSurveyHost.put(host, {:authorization, id}, request, now() + @request_lifetime)

        Page.html(conn, 200, "Sign in", sign_in_form(id))

      {:error, message} ->
        Page.error(conn, 400, message)
    end
  end

  defp authorization_request(
         %{
           "response_type" => "code",
           "client_id" => client_id,
           "redirect_uri" => redirect_uri,
           "scope" => scope,
           "code_challenge" => challenge,
           "code_challenge_method" => "S256"
         } = params,
         %ReferenceSurveyHost{client_id: client_id, redirect_uri: redirect_uri}
       )
       when is_binary(challenge) do
    if "openid" in String.split(scope),
      do:
        {:ok,
         %{
           redirect_uri: redirect_uri,
           state: params["state"],
           nonce: params["nonce"],
           code_challenge: challenge
         }},
      else: {:error, "The scope must include openid."}
  end

  # Never redirect to an unregistered client or redirect URI
  defp authorization_request(_params, _host),
    do: {:error, "Unknown client or redirect URI, or no PKCE (S256)."}

  defp sign_in_form(id) do
    """
    <p>This is a test sign-in: type the member ID (<code>sub</code>) and email to sign in with.</p>
    <form method="post" action="/authorize">
      <input type="hidden" name="request" value="#{Page.escape(id)}">
      <p><label>Member ID <input name="sub" data-testid="host-sub" required></label></p>
      <p><label>Email <input name="email" type="email" data-testid="host-email" required></label></p>
      <p><button type="submit" data-testid="host-sign-in">Sign in</button></p>
    </form>
    """
  end

  @doc "Signs the member in and sends them back to Next with an authorization code."
  def sign_in(%{body_params: %{"request" => id, "sub" => sub, "email" => email}} = conn, host) do
    with {:ok, request} <- ReferenceSurveyHost.take(host, {:authorization, id}),
         true <- Regex.match?(@sub, sub) and String.contains?(email, "@") do
      code = JWT.random_id()
      grant = Map.merge(request, %{sub: sub, email: email})
      :ok = ReferenceSurveyHost.put_new(host, {:code, code}, grant, now() + @code_lifetime)

      query =
        URI.encode_query(
          Map.reject(%{"code" => code, "state" => request.state}, &is_nil(elem(&1, 1)))
        )

      Page.redirect(conn, request.redirect_uri <> "?" <> query)
    else
      _ -> Page.error(conn, 400, "Sign-in expired, or not a valid member ID and email.")
    end
  end

  def sign_in(conn, _host), do: Page.error(conn, 400, "Incomplete sign-in.")

  @doc "Exchanges a code for an ID token."
  def token(%{body_params: params} = conn, %ReferenceSurveyHost{} = host) do
    with :ok <- authenticate_client(conn, params, host),
         %{"grant_type" => "authorization_code", "code" => code, "code_verifier" => verifier} <-
           params,
         {:ok, grant} <- ReferenceSurveyHost.take(host, {:code, code}),
         true <- params["redirect_uri"] == grant.redirect_uri,
         true <- pkce_challenge(verifier) == grant.code_challenge do
      Page.json(conn, 200, %{
        "access_token" => JWT.random_id(),
        "token_type" => "Bearer",
        "expires_in" => @id_token_lifetime,
        "id_token" => id_token(host, grant)
      })
    else
      {:error, :invalid_client} -> Page.json(conn, 401, %{"error" => "invalid_client"})
      _ -> Page.json(conn, 400, %{"error" => "invalid_grant"})
    end
  end

  defp authenticate_client(conn, params, %ReferenceSurveyHost{
         client_id: id,
         client_secret: secret
       }) do
    case credentials(conn, params) do
      [^id, given] when is_binary(given) ->
        if Plug.Crypto.secure_compare(given, secret), do: :ok, else: {:error, :invalid_client}

      _ ->
        {:error, :invalid_client}
    end
  end

  # From an `Authorization: Basic` header, or else from the form (client_secret_post); a
  # malformed header gives no credentials
  defp credentials(conn, params) do
    case get_req_header(conn, "authorization") do
      ["Basic " <> basic] ->
        case Base.decode64(basic) do
          {:ok, decoded} -> String.split(decoded, ":", parts: 2)
          :error -> []
        end

      _ ->
        [params["client_id"], params["client_secret"]]
    end
  end

  defp pkce_challenge(verifier),
    do: :sha256 |> :crypto.hash(verifier) |> Base.url_encode64(padding: false)

  defp id_token(%ReferenceSurveyHost{url: issuer, client_id: client_id, key: key}, grant) do
    now = now()

    %{
      "iss" => issuer,
      "aud" => client_id,
      "sub" => grant.sub,
      "email" => grant.email,
      "email_verified" => true,
      "iat" => now,
      "exp" => now + @id_token_lifetime
    }
    |> put_nonce(grant.nonce)
    |> then(&JWT.sign(key, &1))
  end

  defp put_nonce(claims, nil), do: claims
  defp put_nonce(claims, nonce), do: Map.put(claims, "nonce", nonce)

  defp now, do: System.os_time(:second)
end
