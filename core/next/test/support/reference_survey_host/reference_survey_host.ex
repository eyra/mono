defmodule Next.ReferenceSurveyHost do
  @moduledoc """
  Next's reference survey host: the other side of the panel contract
  (`docs/architecture/panels/contract.md`), small enough to read in one go. It is a panel
  sign-in (interface 2), a launch URL (interface 3) and a questionnaire that returns a
  signed result by redirect and webhook (interface 4). See `README.md` beside it.

  It keeps everything in one ETS table, so it forgets all on a restart: codes, launches,
  used token IDs and who finished which questionnaire.

      {:ok, host} =
        Next.ReferenceSurveyHost.start(
          next_issuer: "http://localhost:4000",
          client_id: "next",
          client_secret: "…",
          redirect_uri: "http://localhost:4000/auth/centerdata/callback"
        )

  Options:

    * `:next_issuer` — Next's issuer, its base URL (required)
    * `:client_id`, `:client_secret`, `:redirect_uri` — Next's client registration at the
      sign-in (required)
    * `:webhook_url` — Next's result webhook, default `<next_issuer>/api/alliance/results`
    * `:port` — default `0`, any free port
    * `:closed` — questionnaire IDs that are closed: a launch returns `unavailable`
    * `:retry_for` — how long a failed webhook is retried, in seconds (default 24 hours,
      as the contract asks); `0` sends it once
    * `:first_retry_ms` — the wait before the first retry, doubled for each next one up to
      an hour (default 1 second)
  """

  alias Next.ReferenceSurveyHost.JWT
  alias Next.ReferenceSurveyHost.Router

  @enforce_keys [:url, :next_issuer, :webhook_url, :client_id, :client_secret, :redirect_uri]
  defstruct [
    :url,
    :next_issuer,
    :webhook_url,
    :client_id,
    :client_secret,
    :redirect_uri,
    :key,
    :table,
    :ref,
    closed: [],
    retry_for: 24 * 60 * 60,
    first_retry_ms: 1_000
  ]

  @doc "Starts a host on `:port` and returns it, with its `url`."
  def start(opts) do
    {:ok, _} = Application.ensure_all_started(:inets)
    table = :ets.new(__MODULE__, [:set, :public])
    ref = :"#{__MODULE__}.#{System.unique_integer([:positive])}"
    port = Keyword.get(opts, :port, 0)

    {:ok, _} = Plug.Cowboy.http(Router, [table: table], port: port, ref: ref)
    url = "http://localhost:#{:ranch.get_port(ref)}"
    next_issuer = Keyword.fetch!(opts, :next_issuer)

    host = %__MODULE__{
      url: url,
      next_issuer: next_issuer,
      webhook_url: Keyword.get(opts, :webhook_url, next_issuer <> "/api/alliance/results"),
      client_id: Keyword.fetch!(opts, :client_id),
      client_secret: Keyword.fetch!(opts, :client_secret),
      redirect_uri: Keyword.fetch!(opts, :redirect_uri),
      closed: Keyword.get(opts, :closed, []),
      retry_for: Keyword.get(opts, :retry_for, 24 * 60 * 60),
      first_retry_ms: Keyword.get(opts, :first_retry_ms, 1_000),
      key: JWT.generate_key(),
      table: table,
      ref: ref
    }

    :ets.insert(table, {:host, host})
    {:ok, host}
  end

  def stop(%__MODULE__{ref: ref}), do: Plug.Cowboy.shutdown(ref)

  @doc false
  def get(table), do: :ets.lookup_element(table, :host, 2)

  @doc "The host's public keys, as it publishes them at `/.well-known/jwks.json`."
  def key_set(%__MODULE__{key: %JWT.Key{public_jwk: jwk}}), do: %{"keys" => [jwk]}

  @doc "Every webhook delivery so far, oldest first: `%{status:, reason:, response:}`."
  def deliveries(%__MODULE__{table: table}) do
    table
    |> :ets.match({{:delivery, :"$1"}, :"$2"})
    |> Enum.sort()
    |> Enum.map(fn [_at, delivery] -> delivery end)
  end

  # Values that are used once (a sign-in code, a launch token ID) or for a while (a
  # questionnaire session), each with the Unix time it expires at

  @doc false
  def put_new(%__MODULE__{table: table}, key, value, expires_at) do
    if :ets.insert_new(table, {key, value, expires_at}), do: :ok, else: {:error, :exists}
  end

  @doc false
  def put(%__MODULE__{table: table}, key, value, expires_at) do
    :ets.insert(table, {key, value, expires_at})
    :ok
  end

  @doc false
  def fetch(%__MODULE__{table: table}, key) do
    now = System.os_time(:second)

    case :ets.lookup(table, key) do
      [{^key, value, expires_at}] when expires_at > now -> {:ok, value}
      _ -> {:error, :not_found}
    end
  end

  @doc false
  def take(%__MODULE__{table: table}, key) do
    now = System.os_time(:second)

    case :ets.take(table, key) do
      [{^key, value, expires_at}] when expires_at > now -> {:ok, value}
      _ -> {:error, :not_found}
    end
  end

  @doc false
  def record_delivery(%__MODULE__{table: table}, delivery) do
    :ets.insert(table, {{:delivery, System.unique_integer([:monotonic])}, delivery})
  end
end
