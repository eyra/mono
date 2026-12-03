defmodule Next.ReferenceSurveyHost.Launch do
  @moduledoc """
  Checks a launch token from Next by the rules of contract §3.3, in their order:

  1. the header: `ES256` or `RS256`, `typ` `questionnaire-launch+jwt`, keys never from
     the header;
  2. the signature, against Next's key set, fetched from the configured issuer — never
     from the token's own `iss` — and fetched again for an unknown `kid` or a set older
     than 5 minutes, at most once a minute however many launches arrive at once; a set
     last fetched more than 15 minutes ago is not used;
  3. `iss` is Next's issuer, `aud` is this host's audience;
  4. `exp` has not passed, with 30 seconds of clock skew;
  5. `jti` has not been used before.
  """

  alias Next.ReferenceSurveyHost
  alias Next.ReferenceSurveyHost.JWT

  @typ "questionnaire-launch+jwt"
  @skew 30
  @refetch_after 60
  @max_age 5 * 60
  @max_usable 15 * 60
  @wait_ms 6_000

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

  # A key from a set fetched less than 5 minutes ago is used as it is. Otherwise the set is
  # fetched again (at most once a minute, by one launch; any other waits for that fetch),
  # and a key from a set fetched less than 15 minutes ago is used: the limits Next applies
  # to a host's keys (contract §4.1), so a key Next removes stops working here within 15
  # minutes, also while Next's set can't be fetched.
  defp next_key(host, kid) do
    with :error <- cached_key(host, kid, @max_age) do
      refresh(host)

      case cached_key(host, kid, @max_usable) do
        {:ok, key} -> {:ok, key}
        :error -> {:error, :unknown_kid}
      end
    end
  end

  defp cached_key(%ReferenceSurveyHost{table: table}, kid, max_age) do
    case :ets.lookup(table, :next_keys) do
      [{:next_keys, keys, fetched_at}] ->
        if now() - fetched_at < max_age, do: find_key(keys, kid), else: :error

      [] ->
        :error
    end
  end

  defp refresh(host) do
    if claim_fetch(host), do: fetch(host), else: await_fetch(host)
  end

  # Atomic, so of concurrent launches only one fetches: the first to claim this minute.
  # The claim is `{:next_keys_claim, claimed_at, :fetching | :done}`.
  defp claim_fetch(%ReferenceSurveyHost{table: table}) do
    now = now()
    older = now - @refetch_after

    :ets.insert_new(table, {:next_keys_claim, now, :fetching}) or
      :ets.select_replace(table, [
        {{:next_keys_claim, :"$1", :_}, [{:"=<", :"$1", older}],
         [{{:next_keys_claim, now, :fetching}}]}
      ]) == 1
  end

  # A failed fetch keeps the keys and the time of the last good one
  defp fetch(%ReferenceSurveyHost{next_issuer: issuer, table: table}) do
    case fetch_keys(issuer <> "/.well-known/jwks.json") do
      {:ok, keys} -> :ets.insert(table, {:next_keys, keys, now()})
      {:error, _} -> :ok
    end
  after
    :ets.update_element(table, :next_keys_claim, {3, :done})
  end

  defp await_fetch(%ReferenceSurveyHost{table: table} = host, waited \\ 0) do
    if waited < @wait_ms and :ets.lookup_element(table, :next_keys_claim, 3) == :fetching do
      Process.sleep(25)
      await_fetch(host, waited + 25)
    end
  end

  defp now, do: System.os_time(:second)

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
