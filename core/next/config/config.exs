import Config

config :mica, saas: Next.SaaS

config :mica, :account,
  auth_methods: %{
    surfconext: %{satellite: true, provider: %{}},
    centerdata: %{satellite: true, provider: %{expose_sub: true}},
    google: %{satellite: true, provider: %{mx_provider: "google"}},
    email: %{satellite: true}
  }

config :mica, :pixel, pool_assets: [:panl, :panl_wide, :panl_dark, :panl_wide_dark]
