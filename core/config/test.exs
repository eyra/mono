import Config

# Feature tests run a real HTTP server on a fixed port and share a database via
# Wallaby's shared-sandbox mode, so concurrent runs (e.g. multiple developer or
# agent sessions) collide on both resources. FEATURE_TEST_SESSION gives each
# session an isolated HTTP port and database. Unset (0) reproduces the default
# port (4002) and database (core_test), so normal single-session runs are
# unchanged.
feature_test_session =
  System.get_env("FEATURE_TEST_SESSION", "0")
  |> case do
    "" -> 0
    n -> String.to_integer(n)
  end

feature_test_port = 4002 + feature_test_session
feature_test_base_url = "http://localhost:#{feature_test_port}"

feature_test_db_suffix =
  if feature_test_session == 0, do: "", else: to_string(feature_test_session)

config :mica,
  name: "Next [test]",
  base_url: feature_test_base_url,
  upload_path: Path.expand("../tmp/uploads_test", __DIR__) |> tap(&File.mkdir_p!/1)

config :mica,
  payment_provider: Systems.Payment.ProviderMock

config :mica, Systems.Payment.Provider.OPP,
  notification_secret: "test_notification_secret",
  merchant_uid: "mer_platform_test"

# Compile in E2E support facilities (e.g. local payment simulator).
config :mica, :enable_e2e_support, true

# A tool ref whose tool was never loaded through the registry fails the test
# (`Systems.Workflow.ToolRefModel.tool/1`) instead of reading as nil.
config :mica, :raise_on_unloaded_tool, true

# Print only errors during test
config :logger, level: :error

# Setup for MinIO
config :ex_aws, :s3,
  scheme: "http://",
  host: "localhost",
  port: 9000

config :ex_aws,
  access_key_id: ["my_access_key"],
  secret_access_key: ["a_super_secret"]

# Only in tests, remove the complexity from the password hashing algorithm
config :bcrypt_elixir, :log_rounds, 1

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :mica, Mica.Repo,
  username: System.get_env("POSTGRES_USER", "postgres"),
  password: System.get_env("POSTGRES_PASS", "postgres"),
  database: "core_test#{feature_test_db_suffix}",
  hostname: System.get_env("POSTGRES_HOST", "localhost"),
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: 33,
  queue_target: 5000

# Reduce password hashing impact on test duration
config :bcrypt_elixir,
  log_rounds: 4

# Paper system configuration for tests
config :mica, :paper,
  # Use smaller file size limit for tests (10MB)
  ris_max_file_size: 10_485_760,
  # Use smaller chunk size for tests (1KB)
  ris_stream_chunk_size: 1_024

# Wallaby configuration
config :wallaby,
  otp_app: :mica,
  base_url: feature_test_base_url,
  driver: Wallaby.Chrome,
  screenshot_dir: "tmp/wallaby_screenshots",
  screenshot_on_failure: true,
  # Silence browser console.log forwarding by default; production JS hooks
  # (TabBar, LiveContent, ...) drown failure messages. Set WALLABY_JS_LOGGER=1
  # to re-enable when debugging a JS-side issue. JS errors (SEVERE) are
  # unaffected and still fail tests via Wallaby.JSError.
  js_logger: if(System.get_env("WALLABY_JS_LOGGER") == "1", do: :stdio, else: nil),
  # Increase wait time for slow CI environments where JS takes longer to execute
  max_wait_time: String.to_integer(System.get_env("WALLABY_MAX_WAIT_TIME", "5000")),
  # Remove the HTTPoison recv_timeout cap on requests to chromedriver. The
  # 5s default fires false-positive `HTTPoison.Error{reason: :timeout}`
  # failures even when the page server-side mount completed promptly,
  # because chromedriver intermittently delays its response to `/url`
  # (POST visit) past 5s under suite load. This is a documented Wallaby
  # gotcha — see https://elixirforum.com/t/workaround-for-wallaby-httpoison-error/29018.
  # Wallaby itself retries 5 times around `HTTPoison.Error{:timeout}`, so an
  # *actually* hung chromedriver still fails fast via the
  # `wait_until_ready` + ExUnit test timeout.
  hackney_options: [recv_timeout: :infinity, hackney: [pool: :wallaby_pool]],
  # CHROME_BINARY / CHROMEDRIVER_PATH select a matching Chrome for Testing pair
  # (CI, or a local Chrome that is ahead of brew's chromedriver).
  chromedriver:
    [
      headless: System.get_env("WALLABY_HEADLESS", "true") == "true",
      binary: System.get_env("CHROME_BINARY"),
      path: System.get_env("CHROMEDRIVER_PATH")
    ]
    |> Enum.reject(fn {_key, value} -> is_nil(value) end)

config :mica, :features,
  member_google_sign_in: true,
  centerdata_sign_in: true,
  password_sign_in: true,
  debug_expire_force: true,
  panl: true,
  panl_post_launch: true,
  opp_phase_3: true,
  e2e: true,
  otp: true

config :mica, Frameworks.UserCheck, client: Frameworks.UserCheck.MockClient

config :mica, Oban, queues: false, plugins: false

# Logs a flag read that no system declares (Mica.FeatureFlags).
config :mica, warn_undeclared_flag_reads: true

config :mica, :content, backend: Systems.Content.LocalFS

config :mica, :feldspar, backend: Systems.Feldspar.LocalFS

# One random signing key per run, for tokens handed to other parties (see
# Systems.Account.Auth.SigningKey); a deployment sets SIGNING_KEY instead (config/runtime.exs).
config :mica, Systems.Account.Auth.SigningKey, keys: :generated

config :mica, Systems.Storage.BuiltIn.LocalFS,
  root_path: Path.expand("../tmp/storage_test", __DIR__)

# Feldspar data donation file storage for tests
config :mica, :feldspar_data_donation,
  path: "/tmp/data_donations_test",
  retention_hours: 336

# Higher rate limit for concurrent upload tests
config :mica, :rate,
  quotas: [
    [service: :feldspar_data_donation, limit: 100, unit: :call, window: :minute, scope: :local],
    [service: :feldspar_log, limit: 100, unit: :call, window: :minute, scope: :local],
    [service: :signup, limit: 100, unit: :call, window: :minute, scope: :local],
    [service: :otp_request, limit: 3, unit: :call, window: :minute, scope: :local],
    [service: :provider_reconcile, limit: 100_000, unit: :call, window: :minute, scope: :global]
  ]

config :mica, :reconciliation, backoff_ms: 0

try do
  import_config "test.secret.exs"
rescue
  File.Error ->
    # Continuing without `test.secret.exs` file...
    nil
end
