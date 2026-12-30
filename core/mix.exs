defmodule Mica.MixProject do
  use Mix.Project

  def cli do
    [
      preferred_envs: [
        "test.ci": :test,
        "test.unit": :test,
        "test.feature": :test,
        "config.snapshot": :test
      ]
    ]
  end

  def project do
    [
      app: :mica,
      version: "0.1.0",
      source_url: "https://github.com/eyra/mono",
      elixir: "~> 1.7",
      elixirc_paths: elixirc_paths(Mix.env()),
      test_paths: test_paths(System.get_env("BUNDLE")),
      compilers: [:phoenix_live_view] ++ Mix.compilers(),
      start_permanent: Mix.env() == :prod,
      consolidate_protocols: Mix.env() != :test,
      aliases: aliases(),
      deps: deps(),
      listeners: [Phoenix.CodeReloader],
      # The release keeps the name `core` (bin/core): the Dockerfile, predeploy and
      # Eyra's AWS deploy tooling call it. The storybook reads component docs from the
      # Docs chunks.
      releases: [core: [strip_beams: [keep: ["Docs"]]]],
      # The main page in the docs
      docs: [
        main: "readme",
        logo: "priv/static/images/logos/products/next.svg",
        extras: [
          {"mica_saas/README.md", filename: "selfhosting", title: "Self hosting"},
          "../README.md",
          "../guides/development_setup.md",
          "../guides/authorization.md"
        ]
      ],
      gettext: [
        write_reference_comments: false
      ],
      dialyzer: [
        plt_file: {:no_warn, "priv/plts/dialyzer.plt"},
        plt_add_apps: [:mix, :ex_unit],
        flags: [
          # :unmatched_returns,
          :error_handling,
          # :race_conditions,
          :no_opaque
        ]
      ],
      test_coverage: [tool: ExCoveralls],
      preferred_cli_env: [
        coveralls: :test,
        "coveralls.detail": :test,
        "coveralls.post": :test,
        "coveralls.html": :test
      ]
    ]
  end

  # Configuration for the OTP application.
  #
  # Type `mix help compile.app` for more information.
  def application do
    [
      mod: {Mica.Application, []},
      extra_applications: [:logger, :runtime_tools, :csv, :ssl]
    ]
  end

  # Specifies which paths to compile per environment.
  # Mica, the Next SaaS and the Self reference SaaS (mica_saas) live side by side
  # in one Mix project until Nova migration step code-split.
  @source_paths ~w(mica/lib mica/systems mica/frameworks next/lib next/systems mica_saas/lib mica_saas/systems)

  defp elixirc_paths(:test), do: @source_paths ++ ["mica/test", "next/test", "mica_saas/test"]
  defp elixirc_paths(_), do: @source_paths

  # One suite per run, on its own composition (config/config.exs): `mix test` runs
  # Mica's, with no SaaS; `BUNDLE=next mix test` Next's and `BUNDLE=self mix test`
  # Self's, each against its own router and endpoint.
  defp test_paths(nil), do: ["mica/test"]
  defp test_paths("next"), do: ["next/test"]
  defp test_paths("self"), do: ["mica_saas/test"]

  # Specifies your project dependencies.
  #
  # Type `mix help deps` for examples and options.
  defp deps do
    [
      # Deps
      {:appsignal_phoenix, "== 2.8.2"},
      {:assent, "== 0.4.0"},
      # Fork supports Phoenix 1.8
      {:bamboo_phoenix,
       github: "eyra/bamboo_phoenix", ref: "014b4d8cef46ddd9dad4c2f7103659aa46764e25"},
      {:bamboo_ses, github: "eyra/bamboo_ses", ref: "04627cf1264291bbe2512420acd07f2f972d5585"},
      {:bamboo, "== 2.5.1"},
      {:bcrypt_elixir, "== 4.0.0"},
      {:cldr_utils, "== 2.29.8", override: true},
      {:csv, "3.2.2"},
      {:ecto_sql, "== 3.15.0"},
      {:esbuild, "== 0.10.1", runtime: Mix.env() == :dev},
      # ex_aws_s3 parses list, multipart-upload and other S3 XML responses only
      # when sweet_xml is loaded; it is optional there, so keep it a direct dep.
      {:ex_aws_s3, "== 2.6.1"},
      {:sweet_xml, "== 0.7.5"},
      # Unreleased commit fixes build warnings in the original repo
      {:faker, "== 0.19.0"},
      {:floki, "== 0.38.5"},
      {:gen_smtp, "1.3.0"},
      {:gettext, "0.26.2"},
      {:hackney, "== 4.15.0"},
      # Frameworks.Pixel.RichText relies on internals of these two; re-check
      # them on a bump of either (rich_text_test.exs and
      # rich_text_timing_test.exs cover each):
      # - html_sanitize_ex: the scrubber's overridable `scrub/1` (its text
      #   clauses remove its whitespace placeholders) and HtmlSanitizeEx.Traverser.
      # - mochiweb_html: `tokens/1`, `parse_tokens/1` and `to_html/1`; the tree
      #   builder searches all open elements for each end tag (quadratic on end
      #   tags that close nothing), closes li/option/dd/dt implicitly and has
      #   no end tags for its void elements; whitespace-only text is dropped
      #   unless written as references; character references are quadratic on
      #   bare `&` and raise above U+10FFFF.
      {:html_sanitize_ex, "== 1.5.6"},
      {:mochiweb, "== 3.6.1"},
      {:httpoison, "3.0.1"},
      {:image, "== 0.75.0"},
      {:jason, "1.4.5"},
      {:libcluster, "== 3.6.1"},
      {:logger_json, "7.0.4"},
      {:live_nest, github: "novasoftwarefoundation/live_nest", tag: "0.1.5"},
      {:mime, "2.0.7"},
      {:nimble_parsec, "1.4.2"},
      {:nimble_options, "== 1.2.0"},
      {:oban, "== 2.24.3"},
      {:packmatic, "2.1.0"},
      {:phoenix_ecto, "== 4.7.1"},
      {:phoenix_html, "4.4.0"},
      {:phoenix_html_helpers, "1.0.1"},
      {:phoenix_inline_svg, "1.4.0"},
      {:phoenix_live_view, "== 1.1.36"},
      {:phoenix_storybook, "1.5.0"},
      {:phoenix_view, "2.0.4"},
      {:phoenix, "== 1.8.19"},
      {:plug_cowboy, "2.9.0"},
      {:postgrex, "== 0.23.1"},
      # Prism's design: the components at compile time, and the CSS and the Tailwind
      # preset from deps/prism_design/targets/web, so one pin decides both.
      {:prism_design,
       git: "https://github.com/novasoftwarefoundation/prism.git", tag: "v0.4.0", subdir: "design"},
      # mica-bff's spec: the BFF blocks (Systems.BFF.Blocks) at compile time.
      {:mica_bff,
       github: "novasoftwarefoundation/mica-bff",
       ref: "bf7930a9d4560e70217dd1cbfb98546cdb84efbe",
       runtime: false},
      {:remote_ip, "== 1.3.0"},
      {:slugify, "1.3.1"},
      {:sqids, "== 0.2.2"},
      {:statistics, "0.6.3"},
      {:tailwind, "== 0.5.3", runtime: Mix.env() == :dev},
      {:telemetry_metrics, "== 1.2.0"},
      {:telemetry_poller, "1.3.0"},
      {:timex, "== 4.0.0"},
      {:typed_struct, "0.3.0"},
      {:tzdata, "== 1.2.2"},
      # i18n
      {:ex_cldr, "== 2.47.6"},
      {:ex_cldr_numbers, "== 2.38.6"},
      {:ex_cldr_dates_times, "== 2.25.8"},
      {:ex_cldr_plugs, "== 1.4.0"},
      # Optional, but recommended for SSL validation with :httpc adapter
      {:certifi, "2.20.0"},
      # Optional, but recommended for SSL validation with :httpc adapter
      {:ssl_verify_fun, "== 1.1.9"},
      # Dev and test deps
      {:ex_machina, "== 2.8.2", only: :test},
      {:file_system, "1.1.1", only: [:dev, :test]},
      {:bypass, "2.1.0", only: :test},
      {:lazy_html, "== 0.1.17", only: :test},
      {:mox, "== 1.3.2", only: :test},
      {:promox, "0.1.4", only: :test},
      {:mock, "0.3.9", only: :test},
      {:wallaby, "0.31.0", only: :test, runtime: false},
      {:phoenix_live_reload, "== 1.7.0", only: :dev},
      {:credo, "1.7.19", only: [:dev, :test], runtime: false},
      {:ex_doc, "== 0.40.5", only: [:dev, :test], runtime: false},
      {:table_rex, "4.1.0"},
      {:dialyxir, "== 1.4.9", only: [:dev, :test], runtime: false},
      {:browser, "0.5.5"}
    ]
  end

  # Aliases are shortcuts or tasks specific to the current project.
  # For example, to install project dependencies and perform other setup tasks, run:
  #
  #     $ mix setup
  #
  # See the documentation for `Mix` for more info on aliases.
  defp aliases do
    [
      setup: [
        "lfs.pull",
        "deps.get",
        "ecto.setup",
        "assets.setup",
        "assets.install",
        "assets.build"
      ],
      "lfs.pull": "cmd git lfs pull",
      "test.unit": ["ecto.create --quiet", "ecto.migrate", "test --exclude feature"],
      # Feature tests drive the browser against priv/static/assets: without a
      # fresh build the pages lack (current) CSS and JS and the features fail.
      "test.feature": [
        "ecto.create --quiet",
        "ecto.migrate",
        "assets.build",
        "test --only feature"
      ],
      "test.js": "cmd --cd assets npm test",
      # Mix runs the `test` task once per invocation, so each suite and half needs
      # its own: Mica's (no SaaS, no feature tests), Next's and Self's.
      "test.ci": [
        "cmd env -u BUNDLE mix test.unit",
        "cmd env BUNDLE=next mix test.unit",
        "cmd env BUNDLE=next mix test.feature",
        "cmd env BUNDLE=self mix test.unit",
        "cmd env BUNDLE=self mix test.feature",
        "test.js"
      ],
      "test.e2e": ["seed", "cmd ./test/e2e/run.sh"],
      "test.smoke": "cmd ./test/smoke/run.sh",
      # Usage: mix test.smoke dev | staging | prod
      seed: "cmd ./scripts/seed",
      "ecto.migrate": &with_migrations_paths("ecto.migrate", &1),
      "ecto.rollback": &with_migrations_paths("ecto.rollback", &1),
      "ecto.migrations": &with_migrations_paths("ecto.migrations", &1),
      "ecto.setup": ["ecto.create", "ecto.migrate"],
      "ecto.reset": ["ecto.drop", "ecto.setup"],
      i18n: [
        "gettext.extract --merge priv/gettext"
      ],
      makedocs: ["deps.get", "docs -o doc/output"],
      prettier: "cmd ./assets/node_modules/.bin/prettier --color --check ./assets/js",
      clean: ["cmd rm -rf deps", "cmd rm -rf _build", "cmd rm -rf priv/cldr"],
      "prettier.fix": "cmd ./assets/node_modules/.bin/prettier --color -w ./assets/js",
      "assets.setup": ["tailwind.install --if-missing", "esbuild.install --if-missing"],
      "assets.install": "cmd --cd assets npm install",
      "assets.build": ["tailwind default", "esbuild default"],
      "assets.deploy": [
        "tailwind default --minify",
        "esbuild default --minify",
        "phx.digest"
      ],
      # One story per function component; the check fails CI when one is missing.
      "storybook.stories": [
        "storybook.gen mica/frameworks/pixel mica/storybook --prefix Frameworks.Pixel",
        "storybook.gen next next/storybook --prefix Next.Systems"
      ],
      "storybook.check": [
        "storybook.gen mica/frameworks/pixel mica/storybook --prefix Frameworks.Pixel --check",
        "storybook.gen next next/storybook --prefix Next.Systems --check"
      ],
      run: "phx.server",
      github_release: "cmd ./scripts/github-release",
      precommit: "cmd --cd .. pre-commit run --all-files",
      "test.e2e":
        "cmd --cd test/e2e npx playwright test --project webkit --repeat-each 10  --workers 1",
      "test.e2e.debug":
        "cmd --cd test/e2e npx playwright test --project webkit --repeat-each 10  --workers 1 --debug",
      "test.e2e.headed":
        "cmd --cd test/e2e npx playwright test --project webkit --repeat-each 10  --workers 1 --headed"
    ] ++ mica_suite_aliases(System.get_env("BUNDLE"))
  end

  # Mica's own suite (`mix test`, no BUNDLE) boots on the composition that
  # mica/test/test_helper.exs puts, so its helper starts the app. A SaaS's test
  # file needs its BUNDLE. The task module is run directly: running it by name
  # would run this alias again.
  defp mica_suite_aliases(nil), do: [test: &mica_suite_test/1]
  defp mica_suite_aliases(_bundle), do: []

  defp mica_suite_test(args) do
    case Enum.find(args, &String.starts_with?(&1, ["next/", "mica_saas/"])) do
      nil ->
        Mix.Task.get!("test").run(["--no-start" | args])

      "next/" <> _ = path ->
        Mix.raise("#{path} is in Next's suite: run it with BUNDLE=next mix test")

      path ->
        Mix.raise("#{path} is in Self's suite: run it with BUNDLE=self mix test")
    end
  end

  # Runs the Ecto task over `Mica.SaaS.migrations_paths/0`, the migrations of Mica
  # and the SaaS's systems, unless the paths are given. The task module is run
  # directly: running it by name would run this alias again.
  defp with_migrations_paths(task, args) do
    Mix.Task.run("app.config", args)

    paths =
      if Enum.any?(args, &String.starts_with?(&1, "--migrations-path")),
        do: [],
        else: Enum.flat_map(migrations_paths(), &["--migrations-path", &1])

    Mix.Task.get!(task).run(args ++ paths)
  end

  # Mica's own suite configures no SaaS (`mix test`): it migrates for the
  # composition its test helper puts, Mica's systems.
  defp migrations_paths do
    unless Mica.Env.get(:saas), do: Mica.SaaS.put_composition(systems: Mica.Systems.all())
    Mica.SaaS.migrations_paths()
  end
end
