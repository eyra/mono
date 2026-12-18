import Config

upload_path =
  File.cwd!()
  |> Path.join("priv")
  |> Path.join("static")
  |> Path.join("uploads")
  |> tap(&File.mkdir_p!/1)

storage_path =
  File.cwd!()
  |> Path.join("priv")
  |> Path.join("storage")
  |> tap(&File.mkdir_p!/1)

feldspar_data_donation_path =
  File.cwd!()
  |> Path.join("priv")
  |> Path.join("static")
  |> Path.join("donations")
  |> tap(&File.mkdir_p!/1)

config :phoenix, :plug_init_mode, :runtime

config :phoenix_live_view,
  debug_heex_annotations: true,
  debug_attributes: true,
  enable_expensive_runtime_checks: true

config :mica, Frameworks.UserCheck, client: Frameworks.UserCheck.MockClient

config :mica,
  domain: "localhost",
  name: "Next [local]",
  payment_webhook_base_url: System.get_env("PAYMENT_WEBHOOK_BASE_URL"),
  upload_path: upload_path

# `mix phx.server` does not load a runtime config. Keep development payment
# flows local unless `core/start` explicitly selects a configured provider.
config :mica, payment_provider: Systems.Payment.Provider.Local

# Logs a flag read that no system declares (Mica.FeatureFlags).
config :mica, warn_undeclared_flag_reads: true

config :mica, Systems.Storage.BuiltIn.LocalFS, root_path: storage_path

config :mica, :feldspar_data_donation,
  path: feldspar_data_donation_path,
  retention_hours: 336

config :mica, :features,
  announcements: true,
  e2e: true,
  leaderboard: true,
  member_google_sign_in: true,
  onyx: true,
  opp_phase_3: true,
  otp: true,
  panl: true,
  panl_post_launch: true,
  participant_report: true,
  password_sign_in: true,
  probe: true,
  storybook: true,
  surfconext_sign_in: true

# Only in tests, remove the complexity from the password hashing algorithm
config :bcrypt_elixir, :log_rounds, 1

config :logger, level: :debug

# Configure your database
cacertfile = System.get_env("DB_CA_PATH")

verify_mode =
  case System.get_env("DB_TLS_VERIFY") do
    "verify_peer" -> :verify_peer
    "verify_none" -> :verify_none
    _ -> :verify_peer
  end

config :mica, skip_webhook_verification: true

config :mica, Mica.Repo,
  username: "postgres",
  password: "postgres",
  database: "next_dev",
  hostname: "localhost",
  ssl: false,
  show_sensitive_data_on_connection_error: true,
  pool_size: 10

# Every Oban plugin and cron of Mica and the systems runs (Mica.ObanConfig).
config :mica, :oban_plugins, enabled: :all

config :mica,
  admins: [
    "*@eyra.co"
  ]

config :mica, :account,
  auth_methods: %{
    surfconext: %{satellite: true, provider: %{}},
    centerdata: %{satellite: true, provider: %{expose_sub: true}},
    google: %{satellite: true, provider: %{mx_provider: "google"}},
    apple: %{satellite: true, provider: %{}},
    email: %{satellite: true},
    mock: %{provider: %{}}
  }

config :mica, :rate,
  prune_interval: 5 * 60 * 1000,
  quota_overrides: [
    [service: "storage_export", limit: 1, unit: "call", window: "hour", scope: "local"],
    # Higher limit for E2E testing - 100MB per hour
    [
      service: "feldspar_data_donation",
      limit: 100_000_000,
      unit: "byte",
      window: "hour",
      scope: "local"
    ]
  ]

config :mica, Mica.ImageCatalog.Unsplash,
  access_key: System.get_env("UNSPLASH_ACCESS_KEY"),
  app_name: System.get_env("UNSPLASH_APP_NAME")

config :mica, image_catalog: Mica.ImageCatalog.Unsplash

# One random signing key per run, for tokens handed to other parties (see
# Systems.Account.Auth.SigningKey); a deployment sets SIGNING_KEY instead (config/runtime.exs).
config :mica, Systems.Account.Auth.SigningKey, keys: :generated

# A local survey host runs on http; a deployment registers https URLs only
config :mica, Systems.Alliance.Model, allow_http: true

config :mica, Systems.Email.Mailer,
  adapter: Bamboo.LocalAdapter,
  default_from_email: "no-reply@example.com"

# Service login for load testing
config :mica, :service_login, key: "dev-test-key"

# #  For Minio (local S3)
# config :ex_aws,
#   scheme: "http://",
#   host: "localhost",
#   port: 9000
#   access_key_id: "my_access_key",
#   secret_access_key: "a_super_secret"

config :mica, :content, backend: Systems.Content.LocalFS

config :mica, :feldspar, backend: Systems.Feldspar.LocalFS

# Compile in E2E support facilities (e.g. local payment simulator).
config :mica, :enable_e2e_support, true

try do
  import_config "dev.secret.exs"
rescue
  File.Error ->
    # Continuing without `dev.secret.exs` file...
    nil
end

# HTTP_PORT moves this server off 4000, e.g. for a second local Mica (runtime.exs
# moves the endpoint). Set after dev.secret.exs, so the Google redirect set here
# wins over the one there; without HTTP_PORT that file's port and Google
# redirect stay.
http_port = System.get_env("HTTP_PORT")
local_url = "http://localhost:#{http_port || 4000}"

if http_port do
  config :mica, Systems.Account.Auth.Google, redirect_uri: "#{local_url}/auth/google/callback"
end

config :mica, base_url: System.get_env("APP_DOMAIN") || local_url

# Opens each sent email in the browser. OPEN_SENT_EMAILS=false leaves them in
# the mailbox at /sent_emails only.
if System.get_env("OPEN_SENT_EMAILS") != "false" do
  config :mica, Systems.Email.Mailer, open_email_in_browser_url: "#{local_url}/sent_emails"
end
