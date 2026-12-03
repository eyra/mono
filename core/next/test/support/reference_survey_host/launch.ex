defmodule Next.ReferenceSurveyHost.Launch do
  @moduledoc """
  Checks a launch token from Next by the rules of contract §3.3, in their order:

  1. the header: `ES256` or `RS256`, `typ` `questionnaire-launch+jwt`, keys never from
     the header;
  2. the signature, against Next's key set, fetched from the configured issuer — never
     from the token's own `iss` — and fetched again for an unknown `kid`, at most once a
     minute;
  3. `iss` is Next's issuer, `aud` is this host's audience;
  4. `exp` has not passed, with 30 seconds of clock skew;
  5. `jti` has not been used before.
  """

  alias Next.ReferenceSurveyHost
  alias Next.ReferenceSurveyHost.JWT

  @typ "questionnaire-launch+jwt"
  @skew 30
  @refetch_after 60

  def verify(%ReferenceSurveyHost{} = host, token) when is_binary(token) do
    with {:ok, %{"kid" => kid}} <- JWT.header(token, @typ),
         {:ok, jwk} <- next_key(host, kid),
         {:ok, claims} <- JWT.verify(token, jwk),
         :ok <- check_claims(host, claims),
         :ok <- use_once(host, claims) do
      {:ok, claims}
    end
  end

  def verify(_host, _token), do: {:error, :no_token}

  defp check_claims(%ReferenceSurveyHost{next_issuer: issuer, url: audience}, %{
         "iss" => issuer,
         "aud" => audience,
         "exp" => exp,
         "sub" => sub,
         "questionnaire_id" => questionnaire_id,
         "return_url" => return_url,
         "jti" => jti
       })
       when is_integer(exp) and is_binary(sub) and is_binary(questionnaire_id) and
              is_binary(return_url) and is_binary(jti) do
    if exp + @skew > System.os_time(:second), do: :ok, else: {:error, :expired}
  end

  defp check_claims(_host, _claims), do: {:error, :invalid_claims}

  # Keeps the token ID until the token can no longer be valid
  defp use_once(host, %{"jti" => jti, "exp" => exp}) do
    case ReferenceSurveyHost.put_new(host, {:launch_jti, jti}, true, exp + @skew) do
      :ok -> :ok
      {:error, :exists} -> {:error, :replayed}
    end
  end

  defp next_key(host, kid) do
    {keys, fetched_at} = cached_keys(host)

    with :error <- find_key(keys, kid) do
      if System.os_time(:second) - fetched_at >= @refetch_after,
        do: fetch_and_find(host, keys, kid),
        else: {:error, :unknown_kid}
    end
  end

  defp cached_keys(%ReferenceSurveyHost{table: table}) do
    case :ets.lookup(table, :next_keys) do
      [{:next_keys, keys, fetched_at}] -> {keys, fetched_at}
      [] -> {[], 0}
    end
  end

  # A failed fetch keeps the keys it had, and counts as a fetch for the once-a-minute limit
  defp fetch_and_find(%ReferenceSurveyHost{next_issuer: issuer, table: table}, cached, kid) do
    keys =
      case fetch_keys(issuer <> "/.well-known/jwks.json") do
        {:ok, keys} -> keys
        {:error, _} -> cached
      end

    :ets.insert(table, {:next_keys, keys, System.os_time(:second)})

    case find_key(keys, kid) do
      {:ok, key} -> {:ok, key}
      :error -> {:error, :unknown_kid}
    end
  end

  defp find_key(keys, kid) do
    case Enum.find(keys, &match?(%{"kid" => ^kid}, &1)) do
      nil -> :error
      key -> {:ok, key}
    end
  end

  defp fetch_keys(url) do
    request = {String.to_charlist(url), [{~c"accept", ~c"application/json"}]}

    with {:ok, {{_, 200, _}, _headers, body}} <-
           :httpc.request(:get, request, [timeout: 5_000], body_format: :binary),
         {:ok, %{"keys" => keys}} when is_list(keys) <- Jason.decode(body) do
      {:ok, keys}
    else
      _ -> {:error, :key_set_unavailable}
    end
  end
end
