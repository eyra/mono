defmodule Systems.Alliance.KeySet do
  @moduledoc """
  The public keys that verify an Alliance's result tokens: the JWK Set Eyra stored for it,
  or the one it publishes at `result_jwks_url`.

  A published set is fetched once and kept for 5 minutes. An unknown `kid` fetches it
  again, so a rotated key works at once. Fetches are limited to one at a time and at most
  one a minute per Alliance on each node, however many tokens arrive at once, and a failed
  fetch keeps the last good keys.
  """

  alias Systems.Alliance

  @max_age_seconds 300
  @retry_after_seconds 60
  @timeout_ms 5_000

  @doc "The JWK with `kid` for `alliance`, or `:error`."
  @spec key(Alliance.Model.t() | map(), String.t()) :: {:ok, map()} | :error
  def key(%Alliance.Model{result_jwks: %{"keys" => keys}}, kid) when is_binary(kid),
    do: find(keys, kid)

  def key(%Alliance.Model{id: id, result_jwks_url: url}, kid)
      when is_binary(url) and is_binary(kid) do
    with :error <- find(current_keys(id, url), kid) do
      find(refresh(id, url), kid)
    end
  end

  defp find(keys, kid) do
    case Enum.find(keys, &match?(%{"kid" => ^kid}, &1)) do
      %{} = jwk -> {:ok, jwk}
      nil -> :error
    end
  end

  defp current_keys(id, url) do
    case cached(id, url) do
      %{keys: keys, fetched_at: fetched_at} when is_integer(fetched_at) ->
        if age(fetched_at) < @max_age_seconds, do: keys, else: refresh(id, url)

      _ ->
        refresh(id, url)
    end
  end

  # One refresh at a time per Alliance on this node; a request that waited for another
  # refresh uses its outcome, since that attempt is less than a minute old.
  defp refresh(id, url) do
    :global.trans({{__MODULE__, id, url}, self()}, fn -> refresh_unlocked(id, url) end, [node()])
  end

  defp refresh_unlocked(id, url) do
    case cached(id, url) do
      %{keys: keys, attempted_at: attempted_at} ->
        if age(attempted_at) < @retry_after_seconds, do: keys, else: fetch_and_keep(id, url)

      nil ->
        fetch_and_keep(id, url)
    end
  end

  defp fetch_and_keep(id, url) do
    now = System.monotonic_time(:second)
    previous = cached(id, url) || %{keys: [], fetched_at: nil}

    entry =
      case fetch(url) do
        {:ok, keys} -> %{keys: keys, fetched_at: now, attempted_at: now}
        :error -> Map.put(previous, :attempted_at, now)
      end

    :persistent_term.put(cache_key(id, url), entry)
    entry.keys
  end

  defp fetch(url) do
    with {:ok, %HTTPoison.Response{status_code: 200, body: body}} <-
           HTTPoison.get(url, [{"accept", "application/json"}],
             timeout: @timeout_ms,
             recv_timeout: @timeout_ms
           ),
         {:ok, %{"keys" => keys}} when is_list(keys) <- Jason.decode(body) do
      {:ok, keys}
    else
      _ -> :error
    end
  end

  defp cached(id, url), do: :persistent_term.get(cache_key(id, url), nil)

  @doc false
  # The cache entry of an Alliance's published key set, for tests.
  def cache_key(id, url), do: {__MODULE__, id, url}

  defp age(at), do: System.monotonic_time(:second) - at
end
