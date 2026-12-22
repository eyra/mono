# Runtime configuration for every deployment (AWS, Fly) and for local
# development. Environment variable values choose the setup, never the
# platform: each setting is read under one name everywhere.
#
# What each environment gets is pinned by the snapshots in
# next/test/config/snapshots/. After a change here, review and update them with
# `mix config.snapshot --update`.
import Config

alias Mica.RuntimeConfig

if config_env() == :dev do
  env_file = Path.expand("../.env", __DIR__)

  if File.exists?(env_file) do
    env_file
    |> File.stream!()
    |> Stream.map(&String.trim/1)
    |> Stream.reject(&(&1 == "" or String.starts_with?(&1, "#")))
    |> Stream.map(fn line ->
      line
      |> String.replace_prefix("export ", "")
      |> String.split("=", parts: 2)
    end)
    |> Enum.each(fn
      [key, value] ->
        unquoted =
          value
          |> String.trim()
          |> String.trim_leading(~s("))
          |> String.trim_trailing(~s("))
          |> String.trim_leading("'")
          |> String.trim_trailing("'")

        System.put_env(key, unquoted)

      _ ->
        :ok
    end)
  end

  config :mica, base_url: System.get_env("APP_DOMAIN") || "http://localhost:4000"

  config :mica, :payment_webhook_base_url, System.get_env("PAYMENT_WEBHOOK_BASE_URL")

  config :mica, Systems.Payment.Provider.OPP,
    base_url: System.get_env("OPP_BASE_URL") || "https://api-sandbox.onlinebetaalplatform.nl/v1",
    api_key: System.get_env("OPP_API_KEY"),
    notification_secret: System.get_env("OPP_NOTIFICATION_SECRET"),
    merchant_uid: System.get_env("OPP_MERCHANT_UID"),
    partner_fee_percentage: String.to_integer(System.get_env("OPP_PARTNER_FEE_PERCENTAGE") || "0")

  # Without PAYMENT_PROVIDER, dev.exs keeps payments on the local provider.
  if System.get_env("PAYMENT_PROVIDER") do
    config :mica, payment_provider: Mica.Config.payment_provider()
  end

  # Unset means no fallback: an untranslated string renders its msgid, which in
  # this app is the raw dotted key. Deliberate on dev/test so gaps are visible.
  config :mica, :gettext_fallback_locale, System.get_env("GETTEXT_FALLBACK_LOCALE")
end

# AppSignal lets these variables override send_params and send_session_data
# from config.exs.
if System.get_env("APPSIGNAL_SEND_PARAMS") not in [nil, "false"] do
  raise "APPSIGNAL_SEND_PARAMS must be unset or false: request params can carry participant ids"
end

if System.get_env("APPSIGNAL_SEND_SESSION_DATA") not in [nil, "false"] do
  raise "APPSIGNAL_SEND_SESSION_DATA must be unset or false: the session can carry participant ids and the session token"
end

# PAYOUT_THRESHOLD_CENTS: the minimum approved balance, in cents, a participant
# can pay out (Systems.Fund.Public.payout_threshold_cents/0). Unset: 500 (€5).
payout_threshold_cents = System.get_env("PAYOUT_THRESHOLD_CENTS", "500")

unless payout_threshold_cents =~ ~r/\A[1-9][0-9]*\z/ do
  raise "PAYOUT_THRESHOLD_CENTS must be a whole number of cents, at least 1"
end

config :mica, :payout_threshold_cents, String.to_integer(payout_threshold_cents)

# The endpoint of the SaaS that runs (`config :mica, saas:`). Its build-time
# config is in `<saas>/config/endpoint.exs`; here it gets its port and, on a
# deployment, its URL and secret. Mica's own tests configure no SaaS, so no endpoint.
endpoint =
  if config_env() == :test and Application.get_env(:mica, :saas) == nil,
    do: nil,
    else: Mica.SaaS.module().endpoint()

# HTTP_PORT moves a dev server off 4000. Set here, so it wins over the port in
# dev.secret.exs.
if config_env() == :dev and System.get_env("HTTP_PORT") do
  config :mica, endpoint, http: [port: String.to_integer(System.get_env("HTTP_PORT"))]
end

# Feature tests reach the endpoint at base_url, which FEATURE_TEST_SESSION sets
# (config/test.exs).
if config_env() == :test and endpoint do
  config :mica, endpoint, http: [port: URI.parse(Application.fetch_env!(:mica, :base_url)).port]
end

if config_env() == :prod do
  env = System.get_env()

  app_name = System.fetch_env!("APP_NAME")
  app_domain = System.fetch_env!("APP_DOMAIN")
  app_mail_domain = System.fetch_env!("APP_MAIL_DOMAIN")
  upload_path = System.fetch_env!("UPLOAD_PATH")

  scheme = "https"
  base_url = "#{scheme}://#{app_domain}"

  config :mica,
    domain: app_domain,
    name: app_name,
    base_url: base_url,
    upload_path: upload_path

  # Deployment environment for seed modules. Defaults to :prod for safety.
  deploy_env = System.get_env("DEPLOY_ENV", "prod") |> String.to_atom()
  config :mica, :deploy_env, deploy_env

  # UserCheck email validation API key
  if usercheck_api_key = System.get_env("USERCHECK_API_KEY") do
    config :mica, Frameworks.UserCheck, api_key: usercheck_api_key
  end

  config :mica, :features, RuntimeConfig.features(env, deploy_env)

  config :mica,
         :admins,
         System.get_env("APP_ADMINS", "") |> String.split() |> Systems.Admin.Public.compile()

  config :mica, endpoint,
    cache_static_manifest: "priv/static/cache_manifest.json",
    server: true,
    secret_key_base: System.fetch_env!("SECRET_KEY_BASE"),
    url: [host: app_domain, scheme: scheme, port: 443],
    http: [
      ip: {0, 0, 0, 0},
      port: String.to_integer(System.get_env("HTTP_PORT", "8000"))
    ]

  # PHOENIX LIVE UPLOAD

  config :mica, MicaWeb.FileUploader,
    max_file_size: System.get_env("STORAGE_UPLOAD_MAX_SIZE", "100000000") |> String.to_integer()

  # OBAN: the queues, plugins and crons come from Mica and the systems
  # (Mica.ObanConfig). ENABLED_OBAN_PLUGINS names the ones that run;
  # FELDSPAR_CLEANUP_SCHEDULE replaces the schedule of the donation cleanup.

  schedule_overrides =
    case env["FELDSPAR_CLEANUP_SCHEDULE"] do
      nil -> []
      schedule -> [data_donation_cleanup: schedule]
    end

  config :mica, :oban_plugins,
    enabled: RuntimeConfig.list(env["ENABLED_OBAN_PLUGINS"]),
    schedule_overrides: schedule_overrides

  # RATE LIMITER: RATE_QUOTAS replaces the default quotas (the systems'
  # rate_quotas/0) of the services it lists; the other services keep their defaults.

  config :mica, :rate, quota_overrides: System.get_env("RATE_QUOTAS", "[]") |> Jason.decode!()

  # SIGN-IN CODES: AUTH_CODE_LIMITS replaces the default limit
  # (Systems.Account.AuthCodeLimits) of each action, count and window it lists.

  if auth_code_limits = System.get_env("AUTH_CODE_LIMITS") do
    config :mica, :auth_code_limits,
      overrides:
        auth_code_limits |> Jason.decode!() |> Systems.Account.AuthCodeLimits.overrides!()
  end

  # CLIENT ADDRESS: TRUSTED_PROXIES lists the proxies (addresses or CIDR ranges)
  # whose X-Forwarded-For gives the client's address. Unset: the loopback and
  # private ranges.

  if trusted_proxies = System.get_env("TRUSTED_PROXIES") do
    config :mica, MicaWeb.Plug.RemoteIp,
      trusted_proxies:
        trusted_proxies |> RuntimeConfig.list() |> MicaWeb.Plug.RemoteIp.trusted_proxies!()
  end

  # MAIL: Mailgun when MAILGUN_API_KEY is set, otherwise Amazon SES.

  config :mica,
         Systems.Email.Mailer,
         RuntimeConfig.mailer(env,
           name: app_name,
           domain: app_domain,
           mail_domain: app_mail_domain,
           mailgun_base_uri: "https://api.eu.mailgun.net/v2"
         )

  # EX AWS: AWS S3 and SES, or an S3-compatible store via AWS_ENDPOINT_URL_S3.

  config :ex_aws, RuntimeConfig.s3(env)

  # AZURE BLOB

  if container = System.get_env("AZURE_BLOB_CONTAINER") do
    config :mica, :azure_storage_backend, container: container
  end

  if storage_account_name = System.get_env("AZURE_BLOB_STORAGE_USER") do
    config :mica, :azure_storage_backend, storage_account_name: storage_account_name
  end

  if sas_token = System.get_env("AZURE_SAS_TOKEN") do
    config :mica, :azure_storage_backend, sas_token: sas_token
  end

  # DATABASE: DATABASE_URL; TLS when DB_CA_PATH is set.

  config :mica, Mica.Repo, RuntimeConfig.repo(env)

  config :mica, Systems.Account.Auth.Google,
    redirect_uri: "#{base_url}/auth/google/callback",
    client_id: System.get_env("GOOGLE_SIGN_IN_CLIENT_ID"),
    client_secret: System.get_env("GOOGLE_SIGN_IN_CLIENT_SECRET")

  config :mica, Systems.Account.Auth.Surfconext,
    redirect_uri: "#{base_url}/auth/surfconext/callback",
    base_url: System.get_env("SURFCONEXT_SITE"),
    client_id: System.get_env("SURFCONEXT_CLIENT_ID"),
    client_secret: System.get_env("SURFCONEXT_CLIENT_SECRET")

  config :mica, Systems.Account.Auth.Centerdata,
    redirect_uri: "#{base_url}/auth/centerdata/callback",
    base_url: System.get_env("CENTERDATA_SITE", "https://messpanel.test.centerdata.nl"),
    client_id: System.get_env("CENTERDATA_CLIENT_ID"),
    client_secret: System.get_env("CENTERDATA_CLIENT_SECRET"),
    authorization_params: [scope: "email"],
    client_authentication_method: :client_secret_post,
    code_verifier: true

  config :mica, Mica.ImageCatalog.Unsplash,
    access_key: System.get_env("UNSPLASH_ACCESS_KEY"),
    app_name: System.get_env("UNSPLASH_APP_NAME")

  if push_api_key = System.get_env("APPSIGNAL_PUSH_API_KEY") do
    config :appsignal, :config,
      otp_app: :mica,
      name: "Next",
      env: app_domain,
      revision: System.get_env("APPSIGNAL_REVISION"),
      push_api_key: push_api_key,
      active: true
  end

  # STORAGE BACKENDS

  config :mica, :storage,
    services:
      System.get_env("STORAGE_SERVICES", "builtin, yoda")
      |> RuntimeConfig.list()
      |> Enum.map(&String.to_atom/1)

  if storage_s3_prefix = System.get_env("STORAGE_S3_PREFIX") do
    config :mica, Systems.Storage.BuiltIn, special: Systems.Storage.BuiltIn.S3

    storage_s3_bucket = System.fetch_env!("AWS_S3_BUCKET")

    # Donations need a private bucket: PUBLIC_S3_BUCKET is publicly readable.
    if storage_s3_bucket == System.get_env("PUBLIC_S3_BUCKET") do
      raise "AWS_S3_BUCKET (#{storage_s3_bucket}) must be a private bucket, not PUBLIC_S3_BUCKET"
    end

    config :mica, Systems.Storage.BuiltIn.S3,
      bucket: storage_s3_bucket,
      prefix: storage_s3_prefix
  else
    config :mica, Systems.Storage.BuiltIn, special: Systems.Storage.BuiltIn.LocalFS

    # Donations must stay out of UPLOAD_PATH: that folder is served without
    # authentication at /uploads and /feldspar/apps. Defaults to a `storage`
    # folder next to it.
    upload_path = Path.expand(upload_path)

    storage_path =
      System.get_env("STORAGE_PATH", Path.join(Path.dirname(upload_path), "storage"))
      |> Path.expand()

    if RuntimeConfig.inside?(storage_path, upload_path) do
      raise "STORAGE_PATH (#{storage_path}) must not be inside UPLOAD_PATH (#{upload_path})"
    end

    config :mica, Systems.Storage.BuiltIn.LocalFS, root_path: storage_path
  end

  if content_s3_prefix = System.get_env("CONTENT_S3_PREFIX") do
    config :mica, :content,
      backend: Systems.Content.S3,
      bucket: System.fetch_env!("PUBLIC_S3_BUCKET"),
      public_url: System.fetch_env!("PUBLIC_S3_URL"),
      prefix: content_s3_prefix
  else
    config :mica, :content, backend: Systems.Content.LocalFS
  end

  if feldspar_s3_prefix = System.get_env("FELDSPAR_S3_PREFIX") do
    config :mica, :feldspar,
      backend: Systems.Feldspar.S3,
      bucket: System.fetch_env!("PUBLIC_S3_BUCKET"),
      # The public URL must point to the root's (bucket) publicly accessible URL.
      # It should have a policy that allows anonymous users to read all files.
      public_url: System.fetch_env!("PUBLIC_S3_URL"),
      prefix: feldspar_s3_prefix
  else
    config :mica, :feldspar, backend: Systems.Feldspar.LocalFS
  end

  config :mica, :paper,
    import_batch_size:
      System.get_env("PAPER_RIS_IMPORT_BATCH_SIZE", "100") |> String.to_integer(),
    import_batch_timeout:
      System.get_env("PAPER_RIS_IMPORT_BATCH_TIMEOUT", "30000") |> String.to_integer(),
    # Maximum allowed RIS file size (default 150MB, supports ~100,000 paper references)
    ris_max_file_size:
      System.get_env("PAPER_RIS_MAX_FILE_SIZE", "157286400") |> String.to_integer(),
    # Chunk size for streaming RIS files (default 64KB)
    # Smaller chunks (8KB-32KB): Better for unreliable networks, lower memory usage
    # Larger chunks (128KB-1MB): Better for fast networks, reduces overhead for large files
    ris_stream_chunk_size:
      System.get_env("PAPER_RIS_STREAM_CHUNK_SIZE", "65536") |> String.to_integer()

  # Data donation temporary file storage
  # Files are stored here before being delivered to the final storage endpoint
  # Default retention is 2 weeks (336 hours), configurable via FELDSPAR_DATA_DONATION_RETENTION
  config :mica, :feldspar_data_donation,
    path: System.fetch_env!("FELDSPAR_DATA_DONATION_PATH"),
    retention_hours:
      System.get_env("FELDSPAR_DATA_DONATION_RETENTION", "336") |> String.to_integer()

  config :mica, :dist_hosts, RuntimeConfig.dist_hosts(env)

  config :mica, Systems.Payment.Provider.OPP,
    base_url: System.get_env("OPP_BASE_URL"),
    api_key: System.get_env("OPP_API_KEY"),
    notification_secret: System.get_env("OPP_NOTIFICATION_SECRET"),
    merchant_uid: System.get_env("OPP_MERCHANT_UID"),
    partner_fee_percentage: String.to_integer(System.get_env("OPP_PARTNER_FEE_PERCENTAGE") || "0")

  config :mica, payment_provider: Mica.Config.payment_provider()

  config :mica,
    auto_approve_timeout: System.get_env("AUTO_APPROVE_TIMEOUT", "14") |> String.to_integer()

  # SERVICE LOGIN API
  # Required for /api/service/login endpoint (load testing, integrations)
  if service_login_key = System.get_env("SERVICE_LOGIN_KEY") do
    config :mica, :service_login, key: service_login_key
  end

  # The keys this host signs tokens for other parties with (a questionnaire launch for a
  # survey host), published at /.well-known/jwks.json: each a base64-encoded PEM EC P-256
  # private key. SIGNING_KEY signs; SIGNING_KEY_PREVIOUS keeps a rotated-out key published
  # until the next deploy. Without SIGNING_KEY (unset or empty) nothing is signed, also when
  # SIGNING_KEY_PREVIOUS is set: a rotated-out key never signs. A malformed key stops the
  # release here, naming the variable and not its value.
  if (signing_key = System.get_env("SIGNING_KEY")) not in [nil, ""] do
    signing_keys =
      [
        {"SIGNING_KEY", signing_key},
        {"SIGNING_KEY_PREVIOUS", System.get_env("SIGNING_KEY_PREVIOUS")}
      ]
      |> Enum.reject(fn {_name, value} -> value in [nil, ""] end)
      |> Enum.map(fn {name, value} ->
        with {:ok, pem} <- Base.decode64(String.replace(value, ~r/\s/, "")),
             %Systems.Account.Auth.SigningKey{} <- Systems.Account.Auth.SigningKey.parse_pem(pem) do
          pem
        else
          _ -> raise "#{name} is not a base64-encoded PEM EC P-256 private key"
        end
      end)

    config :mica, Systems.Account.Auth.SigningKey, keys: signing_keys
  end

  # The Android apps this host vouches for at /.well-known/assetlinks.json:
  # `<package>=<SHA-256 fingerprint>` per signing certificate, separated by commas or
  # whitespace. Each environment lists only its own app (prod: the production app
  # with its Play App Signing certificate). A malformed entry stops the release here.
  if android_app_links = System.get_env("ANDROID_APP_CERT_FINGERPRINTS") do
    entry = ~r/\A([a-z][a-z0-9_]*(?:\.[a-z][a-z0-9_]*)+)=([0-9A-F]{2}(?::[0-9A-F]{2}){31})\z/i

    links =
      android_app_links
      |> String.split([",", " ", "\t", "\n", "\r"], trim: true)
      |> Enum.with_index(1)
      |> Enum.map(fn {link, n} ->
        case Regex.run(entry, link) do
          [_, package, fingerprint] ->
            {package, String.upcase(fingerprint)}

          nil ->
            raise "ANDROID_APP_CERT_FINGERPRINTS: entry #{n} is not " <>
                    "<package>=<SHA-256 fingerprint as 32 colon-separated hex pairs>"
        end
      end)

    config :mica, :android_app_links, links
  end

  # Unset means no fallback: an untranslated string renders its msgid, which in
  # this app is the raw dotted key. Deliberate on dev/test so gaps are visible.
  config :mica, :gettext_fallback_locale, System.get_env("GETTEXT_FALLBACK_LOCALE")

  # Mock sign-in for test environments; never on production.
  if deploy_env != :prod do
    auth_methods =
      Application.get_env(:mica, :account, [])
      |> Keyword.get(:auth_methods, %{})
      |> Map.put(:mock, %{provider: %{}})

    config :mica, :account, auth_methods: auth_methods
  end
end
