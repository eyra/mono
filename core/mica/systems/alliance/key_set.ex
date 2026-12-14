defmodule Systems.Alliance.KeySet do
  @moduledoc """
  The public keys that verify an Alliance's result tokens: the JWK Set stored for it at registration,
  or the one it publishes at `result_jwks_url`.

  A published set is fetched once and kept for 5 minutes. A key in it is used at once,
  also once the set is older: that only starts a refresh in the background, so a result
  never waits for a fetch of a set that has its key. An unknown `kid` fetches the set again
  and waits for that fetch, so a rotated key works at once. Fetches are limited to one at a
  time and at most one a minute per Alliance on each node, however many tokens arrive at
  once (`KeySet.Fetcher`); everyone waiting for a fetch gets its outcome as soon as it
  ends.

  A failed fetch keeps the last good keys, for a grace of 10 minutes past the 5: a set
  last fetched more than 15 minutes ago is no longer used, however the fetches fail. So a
  key the Alliance removed from its set stops working within 15 minutes, also while Next
  can't reach the set; until a fetch succeeds again, results wait (the Alliance's webhook
  retries them).

  A fetch follows up to 3 redirects, each to a URL an Alliance may have (https outside
  development and tests) on the same host as the registered URL (in any letter case), and
  gives up after 10 seconds in all, however slowly a server sends. A redirect to another
  host is logged and not followed.
  """

  require Logger

  alias Systems.Alliance

  @max_age_seconds 300
  @max_usable_seconds 900
  @retry_after_seconds 60
  @timeout_ms 5_000
  @deadline_ms 10_000
  @max_redirects 3
  @redirects [301, 302, 303, 307, 308]

  @doc "The JWK with `kid` for `alliance`, or `:error`."
  @spec key(Alliance.Model.t() | map(), String.t()) :: {:ok, map()} | :error
  def key(%Alliance.Model{result_jwks: %{"keys" => keys}}, kid) when is_binary(kid),
    do: find(keys, kid)

  def key(%Alliance.Model{id: id, result_jwks_url: url}, kid)
      when is_binary(url) and is_binary(kid) do
    case cached_key(id, url, kid) do
      {:ok, jwk} -> {:ok, jwk}
      :error -> find(Alliance.KeySet.Fetcher.refresh(id, url), kid)
    end
  end

  # A key in the kept set is used at once; a set older than 5 minutes is refreshed meanwhile
  defp cached_key(id, url, kid) do
    with %{fetched_at: fetched_at} = entry when is_integer(fetched_at) <- cached(id, url),
         {:ok, jwk} <- find(usable_keys(entry), kid) do
      refresh_when_old(id, url, fetched_at)
      {:ok, jwk}
    else
      _ -> :error
    end
  end

  defp refresh_when_old(id, url, fetched_at) do
    if age(fetched_at) >= @max_age_seconds, do: Alliance.KeySet.Fetcher.refresh_later(id, url)
  end

  defp find(keys, kid) do
    case Enum.find(keys, &match?(%{"kid" => ^kid}, &1)) do
      %{} = jwk -> {:ok, jwk}
      nil -> :error
    end
  end

  @doc false
  # The keys after a refresh: a fetch, unless the last attempt is less than a minute old.
  # `KeySet.Fetcher` runs it, one at a time per Alliance.
  def refresh(id, url) do
    case cached(id, url) do
      %{attempted_at: attempted_at} = entry ->
        if age(attempted_at) < @retry_after_seconds,
          do: usable_keys(entry),
          else: fetch_and_keep(id, url)

      nil ->
        fetch_and_keep(id, url)
    end
  end

  @doc false
  # The keys as they are, for a caller that couldn't wait for a refresh
  def cached_keys(id, url), do: usable_keys(cached(id, url))

  # The keys of a set fetched less than 15 minutes ago; none of an older one
  defp usable_keys(%{keys: keys, fetched_at: fetched_at}) when is_integer(fetched_at) do
    if age(fetched_at) < @max_usable_seconds, do: keys, else: []
  end

  defp usable_keys(_entry), do: []

  defp fetch_and_keep(id, url) do
    now = System.monotonic_time(:second)
    previous = cached(id, url) || %{keys: [], fetched_at: nil}

    entry =
      case fetch_within_deadline(url) do
        {:ok, keys} -> %{keys: keys, fetched_at: now, attempted_at: now}
        :error -> Map.put(previous, :attempted_at, now)
      end

    :persistent_term.put(cache_key(id, url), entry)
    usable_keys(entry)
  end

  # The timeouts bound the connect and each wait for data, not the whole fetch
  defp fetch_within_deadline(url) do
    host = String.downcase(URI.parse(url).host || "")
    task = Task.async(fn -> fetch(url, host, @max_redirects) end)

    case Task.yield(task, deadline_ms()) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> result
      _ -> :error
    end
  end

  defp deadline_ms, do: Keyword.get(Mica.Env.get(__MODULE__) || [], :deadline_ms, @deadline_ms)

  defp fetch(url, host, redirects) do
    # A set is fetched at most once a minute per Alliance: a fresh connection each time, so
    # no pooled one outlives the server it was opened to
    case HTTPoison.get(url, [{"accept", "application/json"}],
           timeout: @timeout_ms,
           recv_timeout: @timeout_ms,
           hackney: [pool: false]
         ) do
      {:ok, %HTTPoison.Response{status_code: 200, body: body}} ->
        decode(body)

      {:ok, %HTTPoison.Response{status_code: status, headers: headers}}
      when status in @redirects and redirects > 0 ->
        with {:ok, next} <- redirect_url(url, host, headers) do
          fetch(next, host, redirects - 1)
        end

      _ ->
        :error
    end
  end

  defp decode(body) do
    case Jason.decode(body) do
      {:ok, %{"keys" => keys}} when is_list(keys) -> {:ok, keys}
      _ -> :error
    end
  end

  # Only to the registered URL's own host, so a redirect can't make Next fetch from
  # another server, such as one inside its own network. Host names are case-insensitive.
  defp redirect_url(url, host, headers) do
    with {_name, location} <-
           Enum.find(headers, fn {name, _value} -> String.downcase(name) == "location" end),
         next = url |> URI.merge(location) |> URI.to_string(),
         true <- Alliance.Model.allowed_url?(next),
         :ok <- same_host(next, host) do
      {:ok, next}
    else
      _ -> :error
    end
  end

  defp same_host(url, host) do
    case URI.parse(url) do
      %URI{host: other} when is_binary(other) ->
        if String.downcase(other) == host, do: :ok, else: refuse_redirect(other, host)

      _ ->
        :error
    end
  end

  defp refuse_redirect(other, host) do
    Logger.warning(
      "[Alliance] didn't follow a key-set redirect from #{host} to another host, #{other}"
    )

    :error
  end

  defp cached(id, url), do: :persistent_term.get(cache_key(id, url), nil)

  @doc false
  # The cache entry of an Alliance's published key set, for tests.
  def cache_key(id, url), do: {__MODULE__, id, url}

  defp age(at), do: System.monotonic_time(:second) - at
end

defmodule Systems.Alliance.KeySet.Fetcher do
  @moduledoc """
  Runs `KeySet.refresh/2` one at a time per Alliance on this node. A caller asks for a
  refresh and waits for it; one that asks while that Alliance's refresh runs waits for the
  same one, and every waiting caller gets its keys the moment it ends.
  """
  use GenServer

  alias Systems.Alliance.KeySet

  # A fetch gives up after 10 seconds (`KeySet`), so a caller always gets its outcome
  @wait_ms 15_000

  def start_link(_opts), do: GenServer.start_link(__MODULE__, %{}, name: __MODULE__)

  @doc "The keys after a refresh of `url`'s set, once it ends."
  def refresh(id, url) do
    GenServer.call(__MODULE__, {:refresh, id, url}, @wait_ms)
  catch
    :exit, _reason -> KeySet.cached_keys(id, url)
  end

  @doc "Starts a refresh of `url`'s set, unless one runs, without waiting for it."
  def refresh_later(id, url), do: GenServer.cast(__MODULE__, {:refresh, id, url})

  @impl true
  def init(refreshes), do: {:ok, refreshes}

  @impl true
  def handle_call({:refresh, id, url}, from, refreshes),
    do: {:noreply, refresh(refreshes, {id, url}, [from])}

  @impl true
  def handle_cast({:refresh, id, url}, refreshes),
    do: {:noreply, refresh(refreshes, {id, url}, [])}

  # The refresh ends with its keys, or, when it crashed, with the keys as they are
  @impl true
  def handle_info({:refreshed, key, keys}, refreshes), do: {:noreply, reply(refreshes, key, keys)}

  def handle_info({:DOWN, _monitor, :process, _pid, :normal}, refreshes),
    do: {:noreply, refreshes}

  def handle_info({:DOWN, monitor, :process, _pid, _reason}, refreshes) do
    case Enum.find(refreshes, fn {_key, {running, _waiting}} -> running == monitor end) do
      {{id, url} = key, _refresh} ->
        {:noreply, reply(refreshes, key, KeySet.cached_keys(id, url))}

      nil ->
        {:noreply, refreshes}
    end
  end

  defp refresh(refreshes, key, callers) do
    case Map.fetch(refreshes, key) do
      {:ok, {monitor, waiting}} ->
        Map.put(refreshes, key, {monitor, callers ++ waiting})

      :error ->
        Map.put(refreshes, key, {start(key), callers})
    end
  end

  defp start({id, url} = key) do
    server = self()

    {_pid, monitor} =
      spawn_monitor(fn -> send(server, {:refreshed, key, KeySet.refresh(id, url)}) end)

    monitor
  end

  defp reply(refreshes, key, keys) do
    case Map.pop(refreshes, key) do
      {{monitor, waiting}, refreshes} ->
        Process.demonitor(monitor, [:flush])
        Enum.each(waiting, &GenServer.reply(&1, keys))
        refreshes

      {nil, refreshes} ->
        refreshes
    end
  end
end
