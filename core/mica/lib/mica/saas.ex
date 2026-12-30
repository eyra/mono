defmodule Mica.SaaS do
  @moduledoc """
  A SaaS built on Mica, and the composition of the configured one.

  Each SaaS has one module that implements this behaviour (`Next.SaaS`,
  `MicaSaas.SaaS`). It lists the systems the SaaS is made of and carries the
  SaaS-level config. The build picks one in its config:

      config :mica, saas: Next.SaaS

  Mica reads the value at runtime only. At boot `validate!/0` builds the
  composition, the contributions of all systems, checks it and caches it; the
  readers below (`signal_handlers/0`, `grants/0`, ...) take their part from
  that cache. Each SaaS has its own router, which splices the routes of its
  systems (`Mica.SaaS.Routes`), so no Mica module is compiled against the
  configured SaaS. Set `:saas` only in the SaaS's config, not in `runtime.exs`:
  the endpoint config of a build is the SaaS's.
  """

  @doc "The systems the SaaS is made of: `Mica.Systems.all() ++` its own systems."
  @callback systems() :: [module()]

  @doc "The SaaS's endpoint, built with `use MicaWeb.Endpoint`."
  @callback endpoint() :: module()

  @doc """
  The SaaS's router, `use Phoenix.Router` with Mica's pipelines and routes
  (`MicaWeb.Pipelines`, `Mica.SaaS.Routes`, `MicaWeb.BaseRoutes`). The endpoint
  plugs it.
  """
  @callback router() :: module()

  @doc "The `MicaWeb.StartPageProvider` implementation."
  @callback start_pages() :: module()

  @doc "The `MicaWeb.Menu.ItemsProvider` implementation."
  @callback menu_items() :: module()

  @doc "The menu builder for a layout."
  @callback menu_builder(:workspace | :website | :stripped) :: module()

  @doc "The product name shown in page titles."
  @callback title() :: String.t()

  @doc "Where a user lands after signing in, unless a return path is set."
  @callback signed_in_page(:creator | :member) :: String.t()

  @doc """
  Where a signed-out user is sent to sign in. Mica has no sign-in pages of its
  own: this callback and the four below name the SaaS's, and none has a default.
  """
  @callback sign_in_page() :: String.t()

  @doc "Where a signed-out user is sent to sign in for a page participants open, which they return to."
  @callback member_sign_in_page(return_to :: String.t()) :: String.t()

  @doc """
  The page that offers every way the SaaS has to sign in (a password, identity
  providers). Mica sends users there after they sign out, reset their password
  or fail to sign in through a provider.
  """
  @callback sign_in_options_page() :: String.t()

  @doc """
  The page where a user enters an email address and is sent on to the way
  they sign in (a one-time code or an identity provider), for a creator or a
  participant. Mica appends a return path.
  """
  @callback identify_page(:creator | :participant) :: String.t()

  @doc """
  The path of the SaaS's session controller: the password sign-in form posts
  to it, and signing out deletes it.
  """
  @callback session_path() :: String.t()

  @doc """
  Where a signed-out user is sent to sign up instead of the password sign-up
  page (`/user/signup/:user_type`), or nil to keep that page. The page's
  `post_signup_action` param is passed along, nil when it has none.
  """
  @callback sign_up_page(
              user_type :: :creator | :participant,
              post_signup_action :: String.t() | nil
            ) :: String.t() | nil

  @doc """
  The SaaS defaults of declared feature flags: `[password_sign_in: true]`. Every
  name must be declared by one of its systems (`c:Mica.System.feature_flags/0`).
  """
  @callback feature_flags() :: keyword(boolean())

  @doc """
  Tool types the SaaS retires itself: those of a system it no longer composes,
  which can't declare them any more (`c:Mica.System.retired_tools/0`).
  """
  @callback retired_tools() :: [atom()]

  @doc "Project item types the SaaS retires itself (`c:Mica.System.retired_project_items/0`)."
  @callback retired_project_items() :: [atom()]

  @optional_callbacks sign_up_page: 2,
                      feature_flags: 0,
                      retired_tools: 0,
                      retired_project_items: 0

  defmacro __using__(_opts) do
    quote do
      @behaviour Mica.SaaS

      def feature_flags, do: []

      def sign_up_page(_user_type, _post_signup_action), do: nil

      def retired_tools, do: []

      def retired_project_items, do: []

      defoverridable sign_up_page: 2,
                     feature_flags: 0,
                     retired_tools: 0,
                     retired_project_items: 0
    end
  end

  require Logger

  @key {__MODULE__, :composition}

  @no_saas "no SaaS: this is a mica-saas test. Mica's own tests run on a composition of " <>
             "Mica's systems; run a test that needs a SaaS in Self's suite (BUNDLE=self) " <>
             "or Next's (BUNDLE=next)"

  @doc """
  The configured SaaS module (`config :mica, saas:`). Raises in the composition
  of Mica's own tests, which has no SaaS (`put_composition/1`), so every
  callback reached through it raises there.
  """
  def module do
    case Mica.Env.get(:saas) do
      nil ->
        if saas?(),
          do:
            raise(
              "config :mica, saas: is not set; the SaaS config (next/config/config.exs, " <>
                "mica_saas/config/config.exs) names the SaaS module"
            ),
          else: raise(@no_saas)

      saas ->
        saas
    end
  end

  @doc """
  False in the composition of Mica's own tests, which has no SaaS module, router
  or endpoint (`put_composition/1`); true otherwise.
  """
  def saas?, do: not match?(%{saas?: false}, :persistent_term.get(@key, nil))

  @doc """
  Builds the composition of the configured SaaS, checks it (`validate!/1`) and
  caches it. `Mica.Application` runs it at boot, before the children start, so
  a broken composition stops the boot. With no SaaS configured it checks the
  composition of Mica's own tests instead, which their test helper puts before
  the boot.
  """
  def validate! do
    {name, composition} =
      if saas?() or Mica.Env.get(:saas) do
        saas = module()
        {inspect(saas), validate!(saas)}
      else
        {"Mica, no SaaS,", check!(nil, composition())}
      end

    :persistent_term.put(@key, composition)
    Logger.info("#{name}: #{length(composition.systems)} systems, composition valid")
    :ok
  end

  @doc """
  The composition of `saas`, after checking it. Raises on:

    * a SaaS module that is no `Mica.SaaS`, or a system that is no `Mica.System`
    * an endpoint that is no `MicaWeb.Endpoint`, or a router that is no
      `Phoenix.Router`
    * a system, signal handler, notifier, sign-in handoff or assignment template
      listed twice, or an event type that two notifiers declare
    * a notify channel, Oban queue, Oban cron, Desktop section id or BFF page
      that two systems declare
    * a flag default that no system declares
    * a permission granted twice, unless the later grant says `widen: true`;
      each widening is logged
    * a notifier event routed to a channel that no system declares
    * a tool or project item type that is no `Mica.Tool` or `Mica.ProjectItem`,
      whose type is no atom, whose type two of them declare, or whose schema two
      of them share; a tool whose `Frameworks.Concept.ToolModel.key/1` is not its
      type
    * a type that is reserved (`:none`) or retired anywhere in the composition,
      since a type is never reused; a retired type that is no atom, or `:none`
    * a director name that two systems declare
  """
  def validate!(saas), do: check!(saas, build(saas))

  defp check!(saas, composition) do
    collect_oban_queues(composition.systems)
    collect_oban_crons(composition.systems)

    unique!(composition.signal_handlers, "signal handler")
    unique!(composition.notifiers, "notifier")
    unique!(Enum.map(notify_events(composition.notifiers), &elem(&1, 0)), "notify event type")
    unique!(composition.sign_in_handoffs, "sign-in handoff")
    unique!(Enum.map(composition.assignment_templates, & &1.id()), "assignment template id")
    check_event_channels!(composition)
    check_grants!(saas, composition.grants)
    check_registry!(composition)

    composition
  end

  # The composition the readers below take their parts from: built on first use,
  # or by `validate!/0` at boot, and cached until the node restarts. A dev server
  # picks up a changed contribution on restart.
  defp composition do
    case :persistent_term.get(@key, nil) do
      nil ->
        composition = validate!(module())
        :persistent_term.put(@key, composition)
        composition

      composition ->
        composition
    end
  end

  defp fetch(part), do: Map.fetch!(composition(), part)

  @doc """
  Test hook: replaces parts of the composition for every process. Returns the
  composition it replaced, to put back when the test ends:

      previous = Mica.SaaS.put_composition(signal_handlers: [MyTest.Switch])
      on_exit(fn -> Mica.SaaS.put_composition(previous) end)

  The result is not checked, so a test can put a broken composition. A test
  that calls it must not be `async`.

  With no SaaS configured and no composition yet, `systems:` builds a
  composition of those systems that is not a SaaS's: Mica's own tests run on
  `put_composition(systems: Mica.Systems.all())`. It has no SaaS module, router
  or endpoint: `module/0`, `endpoint/0` and `router/0` raise in it, and so does
  every `Mica.SaaS` callback.
  """
  def put_composition(parts) do
    parts = Map.new(parts)
    previous = current_or_saas_less(parts)

    case Map.keys(parts) -- Map.keys(previous) do
      [] -> :persistent_term.put(@key, previous |> Map.merge(parts) |> derive())
      unknown -> raise ArgumentError, "not a part of the composition: #{inspect(unknown)}"
    end

    previous
  end

  defp current_or_saas_less(%{systems: systems}) do
    case {:persistent_term.get(@key, nil), Mica.Env.get(:saas)} do
      {nil, nil} -> build_saas_less(systems)
      _ -> composition()
    end
  end

  defp current_or_saas_less(_parts), do: composition()

  @doc false
  def build(saas) do
    systems = checked_systems(saas)

    saas
    |> collect(systems)
    |> Map.merge(%{saas?: true, endpoint: checked_endpoint(saas), router: checked_router(saas)})
  end

  defp build_saas_less(systems) do
    for system <- systems do
      ensure_implements!(system, :routes, "Mica.System", "Mica.SaaS.put_composition/1")
    end

    nil
    |> collect(systems)
    |> Map.merge(%{saas?: false, endpoint: nil, router: nil})
  end

  defp collect(saas, systems) do
    derive(%{
      systems: systems,
      signal_handlers: collect_signal_handlers(systems),
      notifiers: Enum.flat_map(systems, & &1.notifiers()),
      notify_channels: collect_notify_channels(systems),
      admin_panels: Enum.flat_map(systems, & &1.admin_panels()),
      account_tabs: Enum.flat_map(systems, & &1.account_tabs()),
      desktop_sections: collect_desktop_sections(systems),
      profiles: collect_profiles(systems),
      audience_selectors: collect_audience_selectors(systems),
      sign_in_handoffs: Enum.flat_map(systems, & &1.sign_in_handoffs()),
      bff_pages: collect_bff_pages(systems),
      assignment_templates: Enum.flat_map(systems, & &1.assignment_templates()),
      tools: Enum.flat_map(systems, & &1.tools()),
      project_items: Enum.flat_map(systems, & &1.project_items()),
      retired_tools: collect_retired(saas, systems, :retired_tools),
      retired_project_items: collect_retired(saas, systems, :retired_project_items),
      directors: Enum.flat_map(systems, &Enum.to_list(&1.directors())),
      feature_flags: collect_feature_flags(saas, systems),
      grants: collect_grants(systems),
      schemas: saas |> composition_apps(systems) |> collect_schemas()
    })
  end

  # The types a SaaS retires itself (those of a system it no longer composes) and
  # those its systems retire, once each.
  defp collect_retired(saas, systems, callback) do
    own =
      if saas && function_exported?(saas, callback, 0), do: apply(saas, callback, []), else: []

    Enum.uniq(own ++ Enum.flat_map(systems, &apply(&1, callback, [])))
  end

  # Parts computed from other parts, so that `put_composition/1` keeps them in step.
  defp derive(composition),
    do: Map.put(composition, :notify_events, Map.new(notify_events(composition.notifiers)))

  defp notify_events(notifiers) do
    for notifier <- notifiers,
        {type, opts} <- notifier.notify_events(),
        do: {to_string(type), Keyword.get(opts, :channels, [])}
  end

  defp unique!(list, what) do
    case list -- Enum.uniq(list) do
      [] ->
        :ok

      duplicates ->
        raise ArgumentError,
              "#{what} #{inspect(Enum.uniq(duplicates))} is listed more than once"
    end
  end

  defp check_event_channels!(%{notify_events: events, notify_channels: channels}) do
    for {type, event_channels} <- events,
        channel <- event_channels,
        not Map.has_key?(channels, channel) do
      raise ArgumentError,
            "notify event #{inspect(type)} is routed to channel #{inspect(channel)}, " <>
              "which no system declares"
    end

    :ok
  end

  # Tool and project item types are stored by name, so a type is an atom, unique,
  # never reserved or retired (a name is never reused), and maps to one schema; a
  # tool's protocol key is its type until code-registry's release 2 replaces the
  # key with the type.
  defp check_registry!(composition) do
    %{tools: tools, project_items: items, directors: directors} = composition

    for tool <- tools,
        do: ensure_implements!(tool, :type, "Mica.Tool", "a system's tools/0")

    for item <- items,
        do: ensure_implements!(item, :type, "Mica.ProjectItem", "a system's project_items/0")

    check_types!(tools, Mica.Tool.reserved(), composition.retired_tools, "tool type")

    check_types!(
      items,
      Mica.ProjectItem.reserved(),
      composition.retired_project_items,
      "project item type"
    )

    for tool <- tools,
        key = Frameworks.Concept.ToolModel.key(struct(tool.schema())),
        key != tool.type() do
      raise ArgumentError,
            "tool #{inspect(tool)} has type #{inspect(tool.type())}, " <>
              "but its schema's Frameworks.Concept.ToolModel.key/1 is #{inspect(key)}"
    end

    unique!(Enum.map(directors, &elem(&1, 0)), "director")
    :ok
  end

  defp check_types!(modules, reserved, retired, what) do
    types = Enum.map(modules, & &1.type())

    case Enum.reject(types, &(is_atom(&1) and not is_nil(&1))) do
      [] -> :ok
      names -> raise ArgumentError, "#{what} #{inspect(names)} is no atom"
    end

    unique!(types, what)
    unique!(Enum.map(modules, & &1.schema()), "#{what} schema")

    case Enum.filter(types, &(&1 in reserved)) do
      [] -> :ok
      names -> raise ArgumentError, "#{what} #{inspect(names)} is reserved"
    end

    case Enum.reject(retired, &(is_atom(&1) and not is_nil(&1))) do
      [] -> :ok
      names -> raise ArgumentError, "retired #{what} #{inspect(names)} is no atom"
    end

    case Enum.filter(retired, &(&1 in reserved)) do
      [] -> :ok
      names -> raise ArgumentError, "retired #{what} #{inspect(names)} is reserved"
    end

    case Enum.filter(types, &(&1 in retired)) do
      [] ->
        :ok

      names ->
        raise ArgumentError, "#{what} #{inspect(names)} is retired, and a type is never reused"
    end
  end

  # The merge `Mica.Authorization.permission_map/0` makes of its own grants and these.
  defp check_grants!(saas, grants) do
    Frameworks.GreenLight.Permissions.grants_permission_map(
      Mica.Authorization.compiled_permission_map(),
      grants
    )

    for {module, roles, widen: true} <- grants do
      Logger.info(
        "#{inspect(saas || Mica)}: the grant of #{inspect(module)} to #{inspect(roles)} widens another grant"
      )
    end

    :ok
  end

  @doc "The endpoint of the SaaS (`c:endpoint/0`). Mica reaches the endpoint only through this."
  def endpoint, do: fetch(:endpoint) || raise(@no_saas)

  @doc "The router of the SaaS (`c:router/0`), which its endpoint plugs."
  def router, do: fetch(:router) || raise(@no_saas)

  @doc "The systems the SaaS is made of, in `c:systems/0` order."
  def systems, do: fetch(:systems)

  @doc """
  The signal handlers of all systems, sorted by module name within the system
  namespaces: a SaaS system's handler (`Next.Systems.<System>.Switch`) sorts as
  `Systems.<System>.Switch`, among Mica's.
  """
  def signal_handlers, do: fetch(:signal_handlers)

  @doc false
  def collect_signal_handlers(systems),
    do: systems |> Enum.flat_map(& &1.signal_handlers()) |> Enum.sort_by(&handler_order/1)

  defp handler_order(handler) do
    case Module.split(handler) do
      [_saas, "Systems" | rest] -> {Enum.join(["Systems" | rest], "."), inspect(handler)}
      _ -> {inspect(handler), inspect(handler)}
    end
  end

  @doc "The notifiers of all systems, in `systems/0` order."
  def notifiers, do: fetch(:notifiers)

  @doc "The notify event types of all notifiers, to the channels each is routed to: `%{\"type\" => [:email]}`."
  def notify_events, do: fetch(:notify_events)

  @doc "The notification channels of all systems."
  def notify_channels, do: fetch(:notify_channels)

  @doc "The admin panels of all systems, in `systems/0` order."
  def admin_panels, do: fetch(:admin_panels)

  @doc "The account tabs of all systems, in `systems/0` order."
  def account_tabs, do: fetch(:account_tabs)

  @doc "The Desktop sections of all systems, in `systems/0` order."
  def desktop_sections, do: fetch(:desktop_sections)

  @doc "The profiles all systems offer (`Systems.Account.Profile`), in `systems/0` order."
  def profiles, do: fetch(:profiles)

  @doc """
  The `Frameworks.Audience.Selector` modules all systems offer, as a map from each
  selector's `name/0` to its module.
  """
  def audience_selectors, do: fetch(:audience_selectors)

  @doc "The sign-in handoffs of all systems, in `systems/0` order."
  def sign_in_handoffs, do: fetch(:sign_in_handoffs)

  @doc "The BFF pages of all systems."
  def bff_pages, do: fetch(:bff_pages)

  @doc "The assignment templates of all systems, in `systems/0` order."
  def assignment_templates, do: fetch(:assignment_templates)

  @doc "The `Mica.Tool` modules of all systems, in `systems/0` order. Read through `Mica.Tools`."
  def tools, do: fetch(:tools)

  @doc "The `Mica.ProjectItem` modules of all systems, in `systems/0` order. Read through `Mica.ProjectItems`."
  def project_items, do: fetch(:project_items)

  @doc "The retired tool types of the SaaS and its systems. Read through `Mica.Tools.retired/0`."
  def retired_tools, do: fetch(:retired_tools)

  @doc "The retired project item types of the SaaS and its systems. Read through `Mica.ProjectItems.retired/0`."
  def retired_project_items, do: fetch(:retired_project_items)

  @doc "The directors of all systems as `{name, module}`, in `systems/0` order. Read through `Mica.Directors`."
  def directors, do: fetch(:directors)

  @doc "The children of all systems, in `systems/0` order. Read once, at boot."
  def children, do: collect_children(systems())

  @doc "The Oban queues of all systems. Read once, at boot."
  def oban_queues, do: collect_oban_queues(systems())

  @doc "The Oban crons of all systems, in `systems/0` order. Read once, at boot."
  def oban_crons, do: collect_oban_crons(systems())

  @doc "The default rate quotas of all systems, in `systems/0` order. Read once, at boot."
  def rate_quotas, do: Enum.flat_map(systems(), & &1.rate_quotas())

  @doc """
  The Ecto migration paths to run: Mica's own, then those of the systems that
  have their own, in `systems/0` order.
  """
  def migrations_paths do
    [
      Application.app_dir(Mica.Env.app(), "priv/repo/migrations")
      | collect_migrations_paths(systems())
    ]
  end

  @doc """
  The Ecto schemas of every application in the composition: Mica's and those of
  the applications that hold the SaaS module or one of its systems.
  `Mica.Repo.orphan?/2` and `Mica.Authorization` scan them.

  The list comes from the applications, not from a callback per system, so a
  system can't leave one of its schemas out. A schema in an application that
  holds neither the SaaS module nor any of its systems is not in it.
  """
  def schemas, do: fetch(:schemas)

  @doc false
  def composition_apps(saas, systems) do
    [Mica.Env.app() | Enum.map(List.wrap(saas) ++ systems, &Application.get_application/1)]
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
  end

  @doc false
  def collect_schemas(apps) do
    for app <- apps,
        module <- Application.spec(app, :modules) || [],
        Code.ensure_loaded?(module) and function_exported?(module, :__schema__, 1),
        do: module
  end

  @doc false
  def collect_migrations_paths(systems),
    do: Enum.flat_map(systems, &List.wrap(&1.migrations_path()))

  @doc """
  The declared feature flags of all systems, off unless the SaaS turns them on,
  sorted by name.
  """
  def feature_flags, do: fetch(:feature_flags)

  @doc false
  def collect_feature_flags(saas, systems) do
    declared = systems |> Enum.flat_map(& &1.feature_flags()) |> Enum.uniq()
    defaults = if saas, do: saas.feature_flags(), else: []

    case Keyword.keys(defaults) -- declared do
      [] ->
        declared |> Enum.map(&{&1, false}) |> Keyword.merge(defaults) |> Enum.sort()

      undeclared ->
        raise ArgumentError,
              "#{inspect(saas)}.feature_flags/0 sets #{inspect(undeclared)}, " <>
                "which none of its systems declares"
    end
  end

  @doc false
  def collect_children(systems), do: Enum.flat_map(systems, & &1.children())

  @doc false
  def collect_desktop_sections(systems) do
    for system <- systems, section <- system.desktop_sections(), reduce: [] do
      sections ->
        if Enum.any?(sections, &(&1.id() == section.id())) do
          raise ArgumentError,
                "Desktop section id #{inspect(section.id())} is declared by more than one section"
        end

        sections ++ [section]
    end
  end

  @doc false
  def collect_profiles(systems) do
    for system <- systems, profile <- system.profiles(), reduce: [] do
      profiles ->
        if Enum.any?(profiles, &(&1.name() == profile.name())) do
          raise ArgumentError,
                "Profile #{inspect(profile.name())} is declared by more than one module"
        end

        profiles ++ [profile]
    end
  end

  @doc false
  def collect_audience_selectors(systems) do
    for system <- systems, selector <- system.audience_selectors(), reduce: %{} do
      selectors ->
        case Map.fetch(selectors, selector.name()) do
          {:ok, existing} ->
            raise ArgumentError,
                  "Audience selector #{inspect(selector.name())} is declared by " <>
                    "#{inspect(existing)} and #{inspect(selector)}"

          :error ->
            :ok
        end

        Map.put(selectors, selector.name(), selector)
    end
  end

  @doc false
  def collect_bff_pages(systems) do
    Map.merge(
      unique_bff_pages(systems, :bff_pages, "served"),
      unique_bff_pages(systems, :override_bff_pages, "replaced")
    )
  end

  defp unique_bff_pages(systems, callback, verb) do
    for system <- systems, {name, module} <- apply(system, callback, []), reduce: %{} do
      pages ->
        if Map.has_key?(pages, name) do
          raise ArgumentError, "BFF page #{inspect(name)} is #{verb} by more than one system"
        end

        Map.put(pages, name, module)
    end
  end

  @doc false
  def collect_oban_queues(systems) do
    for system <- systems, {name, _limit} = queue <- system.oban_queues(), reduce: [] do
      queues ->
        if Keyword.has_key?(queues, name) do
          raise ArgumentError, "Oban queue #{inspect(name)} is declared by more than one system"
        end

        queues ++ [queue]
    end
  end

  @doc false
  def collect_oban_crons(systems) do
    for system <- systems, {name, _entry} = cron <- system.oban_crons(), reduce: [] do
      crons ->
        if Keyword.has_key?(crons, name) do
          raise ArgumentError, "Oban cron #{inspect(name)} is declared by more than one system"
        end

        crons ++ [cron]
    end
  end

  @doc false
  def collect_notify_channels(systems) do
    for system <- systems, {name, channel} <- system.notify_channels(), reduce: %{} do
      channels ->
        if Map.has_key?(channels, name) do
          raise ArgumentError,
                "notify channel #{inspect(name)} is declared by more than one system"
        end

        Map.put(channels, name, channel)
    end
  end

  @doc """
  The page grants of all systems, in `systems/0` order: `{module, roles}` or
  `{module, %{action => roles}}`, with `widen: true` as a third element when
  the grant widens another one. `Mica.Authorization` merges them into its
  permission map at boot.
  """
  def grants, do: fetch(:grants)

  @doc false
  def collect_grants(systems), do: Enum.flat_map(systems, &system_grants/1)

  defp system_grants(system) do
    case system.grants() do
      grants when is_list(grants) ->
        Enum.map(grants, fn
          {module, roles} = grant when is_atom(module) and (is_list(roles) or is_map(roles)) ->
            grant

          {module, roles, [widen: true]} = grant
          when is_atom(module) and (is_list(roles) or is_map(roles)) ->
            grant

          other ->
            raise ArgumentError, "#{inspect(system)}.grants/0: not a grant: #{inspect(other)}"
        end)

      other ->
        raise ArgumentError,
              "#{inspect(system)}.grants/0 must return a list, got: #{inspect(other)}"
    end
  end

  @doc false
  # The systems of `saas`, after checking that each entry is a `Mica.System`.
  def checked_systems(saas) do
    ensure_implements!(saas, :systems, "Mica.SaaS", "config :mica, saas:")
    systems = saas.systems()

    for system <- systems do
      ensure_implements!(system, :routes, "Mica.System", "#{inspect(saas)}.systems/0")
    end

    case systems -- Enum.uniq(systems) do
      [] ->
        collect_feature_flags(saas, systems)
        systems

      duplicates ->
        raise ArgumentError,
              "#{inspect(saas)}.systems/0 lists #{inspect(Enum.uniq(duplicates))} more than once"
    end
  end

  defp checked_endpoint(saas) do
    endpoint = saas.endpoint()

    ensure_implements!(
      endpoint,
      :__mica_endpoint__,
      "MicaWeb.Endpoint",
      "#{inspect(saas)}.endpoint/0"
    )

    endpoint
  end

  defp checked_router(saas) do
    router = saas.router()
    ensure_implements!(router, :__routes__, "Phoenix.Router", "#{inspect(saas)}.router/0")
    router
  end

  # Checked by a callback, not by the behaviour attribute: naming the behaviour
  # module here would make it a dependency of every caller of the macros.
  defp ensure_implements!(module, callback, behaviour, source) do
    case Code.ensure_compiled(module) do
      {:module, ^module} ->
        unless function_exported?(module, callback, 0) do
          raise ArgumentError,
                "#{source} names #{inspect(module)}, which does not `use #{behaviour}`"
        end

      {:error, reason} ->
        raise ArgumentError,
              "#{source} names #{inspect(module)}, which is not a module (#{reason})"
    end
  end
end
