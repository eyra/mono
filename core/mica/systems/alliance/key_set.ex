defmodule Systems.Alliance.KeySet do
  @moduledoc """
  The public keys that verify an Alliance's result tokens: the JWK Set Eyra stored for it,
  or the one it publishes at `result_jwks_url`. A published set is fetched once and kept
  for 5 minutes; an unknown `kid` fetches it again, at most once a minute, so a rotated
  key works at once without letting a stream of bad tokens hammer the platform.
  """

  alias Systems.Alliance

  @max_age_seconds 300
  @refetch_after_seconds 60
  @timeout_ms 5_000

  @doc "The JWK with `kid` for `alliance`, or `:error`."
  @spec key(Alliance.Model.t() | map(), String.t()) :: {:ok, map()} | :error
  def key(%Alliance.Model{result_jwks: %{"keys" => keys}}, kid) when is_binary(kid),
    do: find(keys, kid)

  def key(%Alliance.Model{id: id, result_jwks_url: url}, kid)
      when is_binary(url) and is_binary(kid) do
    with :error <- find(cached_keys(id, url), kid),
         {:ok, keys} <- refetch(id, url) do
      find(keys, kid)
    end
  end

  defp find(keys, kid) do
    case Enum.find(keys, &match?(%{"kid" => ^kid}, &1)) do
      %{} = jwk -> {:ok, jwk}
      nil -> :error
    end
  end

  defp cached_keys(id, url) do
    case cached(id, url) do
      {keys, fetched_at} ->
        if age(fetched_at) < @max_age_seconds, do: keys, else: fetched_keys(id, url)

      nil ->
        fetched_keys(id, url)
    end
  end

  defp refetch(id, url) do
    case cached(id, url) do
      {_keys, fetched_at} ->
        if age(fetched_at) >= @refetch_after_seconds,
          do: {:ok, fetched_keys(id, url)},
          else: :error

      nil ->
        {:ok, fetched_keys(id, url)}
    end
  end

  defp fetched_keys(id, url) do
    keys =
      case fetch(url) do
        {:ok, keys} -> keys
        :error -> []
      end

    :persistent_term.put(cache_key(id, url), {keys, System.monotonic_time(:second)})
    keys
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
  defp cache_key(id, url), do: {__MODULE__, id, url}
  defp age(fetched_at), do: System.monotonic_time(:second) - fetched_at
end
