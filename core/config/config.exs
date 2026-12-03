# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :mime, :types, %{
  "application/x-research-info-systems" => ["ris"]
}

# Deployment environment used by seed modules to decide which seeds to run.
# Possible values: :local, :dev, :test, :staging, :prod
# Defaults to :local for developer machines (mix dev, mix test).
# Releases override this in runtime.{aws,fly}.exs based on the DEPLOY_ENV env var,
# defaulting to :prod for safety.
config :mica, :deploy_env, :local

# Time zones (license end dates count in Amsterdam time) come from tzdata, also in
# a release task that starts no apps (`Mica.Release`), where Timex doesn't set it.
config :elixir, :time_zone_database, Tzdata.TimeZoneDatabase

# UserCheck email validation. Default to real HTTP client; dev/test override to mock.
config :mica, Frameworks.UserCheck,
  client: Frameworks.UserCheck.HTTPClient,
  base_url: "https://api.usercheck.com",
  timeout: 2_000

# Use Jason for JSON parsing in Phoenix
config :phoenix,
  json_library: Jason,
  filter_parameters: ["password", "secret"]

# Request params and the session can carry participant ids and panel values
# (the affiliate entry /a/:sqid puts them in both), and the session also holds
# the session token, so AppSignal gets neither. runtime.exs refuses
# APPSIGNAL_SEND_PARAMS and APPSIGNAL_SEND_SESSION_DATA, which would override this.
#
# The error backend reports a crashed process (a LiveView, a Task, a GenServer)
# as an error in the "background" namespace. AppSignal turned it off by default
# in 2.16.0; without it, only crashes in web requests and Oban jobs are reported.
#
# Each host's local proxy calls the health check about 149 times a minute.
# Counted, that is nearly all of the requests AppSignal bills.
config :appsignal, :config,
  send_params: false,
  send_session_data: false,
  enable_error_backend: true,
  ignore_actions: ["MicaWeb.HealthController#get"]

# A crash report would otherwise carry the whole conn (params, cookie header,
# session) in its log metadata, which the AppSignal logger handler sends on.
config :plug_cowboy, conn_in_exception_metadata: false

config :esbuild,
  version: "0.17.11",
  default: [
    args:
      ~w(js/app.js js/storybook.js --bundle --target=es2017 --outdir=../priv/static/assets --loader:.worker.min.mjs=file --public-path=/assets --external:/fonts/* --external:/images/*),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ]

config :tailwind,
  version: "3.3.6",
  default: [
    args: ~w(
    --config=tailwind.config.js
    --input=css/app.css
    --output=../priv/static/assets/app.css
  ),
    cd: Path.expand("../assets", __DIR__)
  ]

# Configures Elixir's Logger
config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: [
    :request_id,
    :request_path,
    :query_string,
    :user_agent,
    :method,
    :path,
    :duration_ms,
    :status,
    :remote_ip,
    :bff_spec
  ]

config :plug, :statuses, %{
  403 => "Access Denied",
  404 => "Page not found"
}

config :mica, MicaWeb.FileUploader, max_file_size: 100_000_000

config :mica, :policy_urls,
  next_terms: "https://eyra.notion.site/Terms-of-Service-059c9ffa2ac044a9a888b2bc7fe7bf1c",
  next_privacy: "https://eyra.notion.site/Privacy-7acb32ac39514d68aa4d1b69717d0752",
  panl_terms: "https://panl.nl/terms",
  panl_privacy: "https://panl.nl/privacy"

config :mica,
  greenlight_auth_module: Mica.Authorization,
  image_catalog: Mica.ImageCatalog.Unsplash,
  payment_providers: %{
    "opp" => Systems.Payment.Provider.OPP,
    "local" => Systems.Payment.Provider.Local
  },
  tool_directors: [:assignment]

# Pool slugs for which a brand-mark SVG lives under priv/static/images/logos/pools/.
# A config list, read at runtime, so Logo.pool doesn't stat the filesystem on
# every render. Override per SaaS (see next/config/config.exs).
config :mica, :pixel, pool_assets: []

# Generic compile-time flag for E2E support facilities baked into the build
# (e.g. the local payment simulator routes /payment/local/...). Off by default
# so production never compiles in these stubs; enabled for :dev/:test (see
# dev.exs/test.exs) and for non-production release builds via the
# ENABLE_E2E_SUPPORT build arg.
config :mica, :enable_e2e_support, System.get_env("ENABLE_E2E_SUPPORT", "false") == "true"

config :mica, Systems.Payment.Provider.OPP,
  base_url: "https://api-sandbox.onlinebetaalplatform.nl/v1",
  partner_fee_percentage: 0

config :gettext, default_locale: "en"

config :mica, MicaWeb.Gettext, locales: ~w(en es de it nl ro lt)

config :phoenix_inline_svg,
  dir: "./assets/static/images",
  default_collection: "icons"

# Queues: Mica's and the systems' (Mica.ObanConfig); a queue listed under
# `queues:` keeps the limit set here, and `queues: false` turns them all off.
config :mica, Oban, repo: Mica.Repo

config :assent, http_adapter: Assent.HTTPAdapter.Httpc

# Default quotas come from the systems (rate_quotas/0). `quota_overrides`
# (RATE_QUOTAS in releases) replaces the quotas of the services it lists; the
# other services keep their defaults. Setting `quotas:` here replaces all
# defaults. A service without any quota is not limited. The Feldspar donate and
# log API has none: its requests come through the proxy, so a per-IP limit
# would cover every participant on a node.
config :mica, :rate, prune_interval: 60 * 60 * 1000

# Reconciliation sweep: base back-off (ms) for provider retries/throttle waits.
config :mica, :reconciliation, backoff_ms: 200

config :mica, ecto_repos: [Mica.Repo]

config :mica, Systems.Email.Mailer,
  adapter: Bamboo.TestAdapter,
  default_from_email: "no-reply@example.com"

config :mica, Systems.Account.Auth.Surfconext,
  client_id: "not-set",
  client_secret: "not-set",
  base_url: "https://connect.test.surfconext.nl",
  redirect_uri: "not-set"

config :mica, Systems.Account.Auth.Centerdata,
  client_id: "not-set",
  client_secret: "not-set",
  base_url: "https://messpanel.test.centerdata.nl",
  redirect_uri: "not-set",
  authorization_params: [scope: "email"],
  client_authentication_method: :client_secret_post,
  code_verifier: true

# Domains routed to Surfconext SSO on the email-first auth page.
# Override in runtime config per environment.
config :mica, :surfconext_domains, []

config :mica, Systems.Account.Auth.Google,
  client_id: System.get_env("GOOGLE_SIGN_IN_CLIENT_ID"),
  client_secret: System.get_env("GOOGLE_SIGN_IN_CLIENT_SECRET"),
  redirect_uri: "http://localhost:4000/auth/google/callback"

config :mica, Mica.ImageCatalog.Unsplash,
  access_key: "",
  app_name: "Mica"

config :mica, :s3, bucket: "port"

config :mica, :ssl,
  client: :native,
  directory_url: {:internal, port: 4002},
  db_folder: Path.join("tmp", "site_encrypt_db"),
  domains: ["localhost"],
  emails: ["admin@localhost"]

config :mica, :ssl_proxied, {:ok, "true"} == System.fetch_env("SSL_PROXIED")

config :mica, :version, System.get_env("VERSION", "dev")

config :mica, :assignment, external_panels: ~w(liss ioresearch generic)

config :mica, :storage,
  services: ~w(builtin yoda),
  job_scheduler: Systems.Storage.JobScheduler.Oban

# Default built-in storage backend (can be overridden in runtime.exs for production)
config :mica, Systems.Storage.BuiltIn, special: Systems.Storage.BuiltIn.LocalFS

# The endpoints of all SaaSes. Until step code-split every build compiles them all.
import_config "../next/config/endpoint.exs"
import_config "../mica_saas/config/endpoint.exs"

# The SaaS config, which names the SaaS module (`config :mica, saas:`). The
# BUNDLE build argument (or a local `.bundle` file) picks the SaaS until step
# code-split. Tests take BUNDLE only: without it they configure no SaaS and
# run Mica's own suite, mica/test (`mix test`); `BUNDLE=next mix test` runs
# Next's, `BUNDLE=self mix test` Self's.
default_bundle =
  case File.read(".bundle") do
    {:ok, bundle} -> String.trim(bundle)
    {:error, _} -> "next"
  end

bundle =
  if config_env() == :test,
    do: System.get_env("BUNDLE"),
    else: System.get_env("BUNDLE", default_bundle)

if bundle do
  saas_dir = Map.fetch!(%{"next" => "next", "self" => "mica_saas"}, bundle)
  import_config "../#{saas_dir}/config/config.exs"
end

config :mica, :zircon,
  screening: [
    agent_module: Next.Systems.Zircon.Screening.HumanAgent
  ]

# Paper system import configuration
config :mica, :paper,
  import_batch_size: 100,
  import_batch_timeout: 30_000,
  # Maximum allowed RIS file size (default 150MB - supports ~100,000 paper references)
  ris_max_file_size: 157_286_400,
  # Chunk size for streaming RIS files (default 64KB)
  ris_stream_chunk_size: 65_536

config :ex_aws, http_client: Mica.ExAws.Hackney

# hackney 4 offers HTTP/2 over ALPN by default; outbound HTTPS stays on HTTP/1.1
# as it was on hackney 1.x.
config :hackney, default_protocols: [:http1]

# Temp file store for Storage system (stores data donations before delivery)
config :mica, :temp_file_store, module: Systems.Feldspar.DataDonationFolder

import_config "#{config_env()}.exs"
