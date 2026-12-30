defmodule Mica.System do
  @moduledoc """
  The contract of one system: what it contributes to the SaaS it is part of.

  Every system that contributes something has one `_system.ex`, next to its
  `_routes.ex` and `_switch.ex`, defining `Systems.X.System` (or `Next.X.System`,
  `MicaSaas.X.System` for a SaaS's own systems). A SaaS lists its systems in
  `c:Mica.SaaS.systems/0`; `Mica.SaaS` collects their contributions.

      defmodule Systems.Pool.System do
        use Mica.System

        def routes do
          quote do
            require Systems.Pool.Routes
            Systems.Pool.Routes.routes()
          end
        end

        def grants do
          [
            {Systems.Pool.LandingPage, [:visitor, :member, :owner]},
            {Systems.Pool.ContentPage, [:admin]}
          ]
        end
      end

  System modules are data modules and never call system code. The router reads
  `override_routes/0` and `routes/0` at compile time, so these return quoted
  code. The other callbacks return plain values, which `Mica.SaaS` collects
  (`grants/0` at boot, for `Mica.Authorization`).

  A SaaS extends Mica's systems only through its own systems, for example by
  shadowing Mica's sign-in routes with `override_routes/0`.

  Callbacks are only ever added with a default; removing or changing one breaks
  the contract with every SaaS.
  """

  @doc """
  Routes that must match before every other route, such as a SaaS's own sign-in
  pages. Spliced at the top of each SaaS router by
  `Mica.SaaS.Routes.override_routes/1`, in `c:Mica.SaaS.systems/0` order.
  """
  @callback override_routes() :: Macro.t() | nil

  @doc """
  The system's routes, spliced into each SaaS router by
  `Mica.SaaS.Routes.system_routes/1`, in `c:Mica.SaaS.systems/0` order.
  """
  @callback routes() :: Macro.t() | nil

  @doc """
  The system's page grants: `{module, roles}` as for `grant_access/2`, or
  `{module, %{action => roles}}` as for `grant_actions/2`. A permission is
  granted once; a grant that adds roles to a permission granted before says so
  with `widen: true` as a third element (`{module, roles, widen: true}`), and
  is logged at boot.
  """
  @callback grants() ::
              [
                {module(), [atom()] | %{atom() => [atom()]}}
                | {module(), [atom()] | %{atom() => [atom()]}, [widen: true]}
              ]

  @doc """
  The system's `Frameworks.Signal.Handler` modules (its `_switch.ex`).
  `c:Mica.SaaS.signal_handlers/0` dispatches to all of them, sorted by module name.
  """
  @callback signal_handlers() :: [module()]

  @doc "The system's `Systems.Notify.EventDeclaration` modules (its `_notify.ex`)."
  @callback notifiers() :: [module()]

  @doc "The notification channels the system delivers: name to `Systems.Notify.Channel` module."
  @callback notify_channels() :: %{atom() => module()}

  @doc """
  The system's `Systems.Admin.Panel` modules: tabs on the Admin page, shown
  after the panels of earlier systems in `c:Mica.SaaS.systems/0`.
  """
  @callback admin_panels() :: [module()]

  @doc """
  The system's `Systems.Account.Tab` modules: tabs on the account page, shown
  after the tabs of earlier systems in `c:Mica.SaaS.systems/0`.
  """
  @callback account_tabs() :: [module()]

  @doc """
  The system's `Systems.Account.Profile` modules: the profiles an admin can give a
  user on the Admin page, after those of earlier systems in `c:Mica.SaaS.systems/0`.
  """
  @callback profiles() :: [module()]

  @doc """
  The system's `Frameworks.Audience.Selector` modules: the conditions an Audience can
  name, as `{name, arg}`. Each selector's name is unique in the SaaS.
  """
  @callback audience_selectors() :: [module()]

  @doc """
  The system's `Systems.Desktop.Section` modules: sections on the Desktop page,
  before or after Recent items as each section's `placement/0` says, and after
  the sections of earlier systems in `c:Mica.SaaS.systems/0` with the same
  placement.
  """
  @callback desktop_sections() :: [module()]

  @doc """
  The system's `Systems.Account.SignInHandoff` modules. When an
  identity-provider sign-in ends, the first one that takes it answers instead
  of the site, in `c:Mica.SaaS.systems/0` order.
  """
  @callback sign_in_handoffs() :: [module()]

  @doc """
  The system's `Systems.Assignment.TemplateExtension` modules: assignment
  templates offered next to the built-in `Systems.Assignment.Templates`.
  """
  @callback assignment_templates() :: [module()]

  @doc """
  The system's `Mica.Tool` modules: the tool types a workflow item can hold.
  Each type name is unique in the composition; `Mica.Tools` reads them.
  """
  @callback tools() :: [module()]

  @doc """
  The system's `Mica.ProjectItem` modules: the types a project item can hold.
  Each type name is unique in the composition; `Mica.ProjectItems` reads them.
  """
  @callback project_items() :: [module()]

  @doc """
  The tool types the system used to register and no longer does, for example
  `[:graphite]`. Their references stay and load without a tool, and no tool may
  take the name again.
  """
  @callback retired_tools() :: [atom()]

  @doc """
  The project item types the system used to register and no longer does. Their
  items stay and load without a target, and no item type may take the name again.
  """
  @callback retired_project_items() :: [atom()]

  @doc """
  The directors the system offers: name to module, for example
  `%{assignment: Systems.Assignment.Director}`. The stored `director` of a tool,
  pool or promotion names one of them; `Mica.Directors` reads them.
  """
  @callback directors() :: %{atom() => module()}

  @doc """
  The BFF pages the system serves: page name to `Systems.BFF.Page` module, for
  example `%{home: Systems.Home.BFFPage}`. The BFF serves a page only when the
  mica-bff spec lists it (`Systems.BFF.Blocks.pages/0`).
  """
  @callback bff_pages() :: %{atom() => module()}

  @doc """
  BFF pages the system serves in place of another system's, as `bff_pages/0` lists
  them: a SaaS's system replaces Mica's `home` this way, as `override_routes/0`
  replaces routes. Two systems replacing the same page fail at boot.
  """
  @callback override_bff_pages() :: %{atom() => module()}

  @doc """
  Processes the system needs, started under `Mica.Supervisor` after
  `Phoenix.PubSub` and before Oban, in `c:Mica.SaaS.systems/0` order.
  """
  @callback children() :: [Supervisor.child_spec() | {module(), term()} | module()]

  @doc "The Oban queues the system's workers use, with their limits: `[email_delivery: 1]`."
  @callback oban_queues() :: keyword(pos_integer())

  @doc """
  The system's Oban cron jobs, by the name `ENABLED_OBAN_PLUGINS` enables them
  with: `[advert_expiration: {"*/5 * * * *", Systems.Advert.ExpirationWorker}]`.
  An entry is an `Oban.Plugins.Cron` crontab entry. A cron runs only where its
  name is enabled (`Mica.ObanConfig`).
  """
  @callback oban_crons() :: keyword({String.t(), module()} | {String.t(), module(), keyword()})

  @doc """
  The default `Systems.Rate` quotas of the services the system limits, as keyword
  lists: `[service: :signup, limit: 5, unit: :call, window: :minute, scope: :local]`.
  """
  @callback rate_quotas() :: [keyword()]

  @doc """
  The feature flags the system reads, as names. A declared flag is off unless
  `c:Mica.SaaS.feature_flags/0` or the app config turns it on. Several systems
  may declare the same flag.
  """
  @callback feature_flags() :: [atom()]

  @doc """
  Seeds the records the system needs in the deploy environment (`:prod`,
  `:staging`, `:dev`, `:test`, `:local`). `Mica.Seeds` runs it on every
  deployment, after Mica's own seeds and in `c:Mica.SaaS.systems/0` order, so
  it must be idempotent.
  """
  @callback seeds(deploy_env :: atom()) :: :ok

  @doc """
  The absolute path of the system's own Ecto migrations, or `nil` when its
  tables are in Mica's migrations. Migrated with Mica's, see
  `Mica.SaaS.migrations_paths/0`.
  """
  @callback migrations_path() :: Path.t() | nil

  defmacro __using__(_opts) do
    quote do
      @behaviour Mica.System

      def override_routes, do: nil
      def routes, do: nil
      def grants, do: []
      def signal_handlers, do: []
      def notifiers, do: []
      def notify_channels, do: %{}
      def admin_panels, do: []
      def account_tabs, do: []
      def desktop_sections, do: []
      def profiles, do: []
      def audience_selectors, do: []
      def sign_in_handoffs, do: []
      def assignment_templates, do: []
      def tools, do: []
      def project_items, do: []
      def retired_tools, do: []
      def retired_project_items, do: []
      def directors, do: %{}
      def bff_pages, do: %{}
      def override_bff_pages, do: %{}
      def children, do: []
      def oban_queues, do: []
      def oban_crons, do: []
      def rate_quotas, do: []
      def feature_flags, do: []
      def seeds(_deploy_env), do: :ok
      def migrations_path, do: nil

      defoverridable Mica.System
    end
  end
end
