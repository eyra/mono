# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Nova migration

This codebase is being split into **Mica** (generic, owned by Nova Software Foundation) and **Next** (Eyra's SaaS on Mica). The [plan](../docs/nova-migration/plan.md) and [design](../docs/nova-migration/design.md) are the source of truth. Every change follows these rules now:

- No new PaNL, VU or other Eyra specifics in generic systems.
- Systems contribute through `Mica.System`: one `_system.ex` (`Systems.X.System`) per system; the SaaS composes them through `Mica.SaaS` (`Next.SaaS`, `MicaSaas.SaaS`). New pages, routes and grants go in the system's `_system.ex` (`routes/0`, `grants/0`), not in `mica/lib/mica/authorization.ex` or a SaaS router. So do its signal handlers, notifiers and notify channels (`signal_handlers/0`, `notifiers/0`, `notify_channels/0`): a `_switch.ex` or `_notify.ex` that no `_system.ex` lists never runs. Its supervised processes, Oban queues and crons and default rate quotas go there too (`children/0`, `oban_queues/0`, `oban_crons/0`, `rate_quotas/0`), not in `Mica.Application` or the config files; a cron runs only where `ENABLED_OBAN_PLUGINS` names it (every cron in dev). So do its tabs on the Admin page and the account page (`admin_panels/0` with `Systems.Admin.Panel` modules, `account_tabs/0` with `Systems.Account.Tab` modules), and its sections on the Desktop page (`desktop_sections/0` with `Systems.Desktop.Section` modules), its assignment templates (`assignment_templates/0`), and the profiles an admin can give a user (`profiles/0` with `Systems.Account.Profile` modules). Its idempotent seeds go in `seeds/1` (run by `Mica.Seeds` after Mica's), and a system with its own migrations folder returns it from `migrations_path/0` (migrated with Mica's through `Mica.SaaS.migrations_paths/0`). It declares the feature flags it reads (`feature_flags/0`, names only): a declared flag is off unless the SaaS's `feature_flags/0` or the app config turns it on, and a flag nobody declares is off. A new system with a `_system.ex` is listed in `Mica.Systems.all/0` (Mica) or in the SaaS's `systems/0`.
- Mica only contains code under Nova governance; custom and experimental systems start in Next.
- One database. Every table is owned by Mica or by the SaaS; foreign keys only point from the SaaS to Mica.
- New code goes in the folder of its future owner: `mica/`, `next/`, or `mica_saas/` for the Self reference SaaS. Code under `mica/` must not name SaaS modules (Next or Self) or hard-code PaNL, VU or Eyra specifics, and `next/` and `mica_saas/` must not name each other's modules. CI enforces this with `scripts/boundary_check.exs` and `boundary_allowlist.exs`; the allowlist may only shrink.
- Read and write application config through `Mica.Env` (`get/2`, `fetch!/1`, `put/2`, the `compile_env/2` macro, `app/0`), never `Application.*(:mica, ...)`. Config files and tests are exempt; the credo check `Credo.Check.Warning.MicaEnvAccess` enforces it.
- SaaS code uses its own web module, so its `~p` is verified against that SaaS's router: `use NextWeb, :routed_live_view` under `next/`, `use MicaSaasWeb, …` under `mica_saas/`, never `use MicaWeb, …` (Mica's other modules, such as `use MicaWeb.LiveForm`, are fine). The credo check `Credo.Check.Warning.SaasWebModule` enforces it; `elixir scripts/use_saas_web.exs` rewrites the old form.
- Mica has no router of its own, so Mica code builds its paths with `~m` ("m for Mica path", `MicaWeb.Path`), never `~p`: `~m` builds the same path as `~p` and records it. Every SaaS checks the recorded paths against its router with `MicaWeb.PathCheck` (a compile warning, `next/test/next_web/path_check_test.exs` and `mica_saas/test/mica_saas_web/path_check_test.exs`, and `mix nova.snapshot`): each must match a route that a Mica module serves, or one of the SaaS's override routes. The credo check `SaasWebModule` stops `~p` under `mica/`; `elixir scripts/mica_paths.exs` rewrites the old form.

## CRITICAL DEBUGGING PRINCIPLE

**NEVER ASSUME - ALWAYS INVESTIGATE**

Before attempting any fix:
1. **Trace the actual error** - Find where the error originates, not where you think it might be
2. **Verify data structures** - Check what data is actually being passed vs. what's expected
3. **Understand the context** - Know why there's a mismatch before proposing solutions
4. **Test your hypothesis** - Verify your understanding before making changes

Making changes based on assumptions without investigation leads to:
- Fixing the wrong problem
- Breaking other parts of the system
- Missing the real issue entirely

Always investigate first, understand second, fix third.

## Development Commands

### Setup and Dependencies
- `mix setup` - Full project setup (deps, database, assets)
- `mix deps.get` - Install Elixir dependencies
- `cd assets && npm install` - Install frontend dependencies

### Database
- `mix ecto.setup` - Create and migrate database
- `mix ecto.migrate` - Run database migrations
- `mix ecto.reset` - Drop and recreate database
- `mix seed` - Run idempotent seeds for the current deploy environment (`Mica.Seeds.seed/0`)

### Testing
- `mix test --warnings-as-errors` - Run Mica's tests, `mica/test` (ALWAYS use `--warnings-as-errors`); `BUNDLE=next mix test` runs Next's, `BUNDLE=self mix test` Self's, `mix test.ci` all three
- `mix test mica/test/path/to/specific_test.exs --warnings-as-errors` - Run a specific test file (`BUNDLE=next` for a file under `next/test`, `BUNDLE=self` under `mica_saas/test`)
- `mix test --cover --warnings-as-errors` - Run tests with coverage

### Development Server
- `mix phx.server` or `mix run` - Start development server on port 4000 (`HTTP_PORT` changes the port, `OPEN_SENT_EMAILS=false` stops sent emails opening in the browser; see `guides/development_setup.md`)

### Code Quality
- `mix compile --warnings-as-errors` - Compile with warnings as errors (ALWAYS use this)
- `mix credo` - Run static code analysis
- `mix dialyzer` - Run type checking
- `mix format` - Format Elixir code
- `./assets/node_modules/.bin/prettier --check ./assets/js` - Check JS formatting
- `./assets/node_modules/.bin/prettier -w ./assets/js` - Format JS code

**CRITICAL RULE: Always compile and test with --warnings-as-errors flag. ALL warnings must be fixed immediately at the exact line numbers reported.**

### Assets
- `mix assets.build` - Build frontend assets
- `mix assets.deploy` - Build and minify assets for production

### Internationalization
- `mix i18n` - Extract translation strings
- **IMPORTANT**: When introducing new `dgettext` keys, always run `mix gettext.extract --merge` and add English translations to the appropriate `.po` files in `priv/gettext/en/LC_MESSAGES/`

## Tigris Object Storage (S3) Configuration

### Public Bucket Setup
1. **Enable public access**: `fly storage update <bucket-name> --public --yes`
2. **Verify status**: `fly storage status <bucket-name>` should show `Public = True`

### Public URL Format - CRITICAL
**ALWAYS use `t3.storage.dev` domain for public URLs, NOT `fly.storage.tigris.dev`**

- ✅ Correct: `https://<bucket-name>.t3.storage.dev/<key>`
- ❌ Wrong: `https://fly.storage.tigris.dev/<bucket-name>/<key>` (hyphens in domain cause issues)
- ❌ Wrong: `https://<bucket-name>.fly.storage.tigris.dev/<key>` (hyphens in domain cause issues)

The `PUBLIC_S3_URL` secret should be set to: `https://<bucket-name>.t3.storage.dev`

### Feldspar App Storage
- Feldspar apps are uploaded to `feldspar/<uuid>/` prefix in the bucket
- The public URL is constructed as `{PUBLIC_S3_URL}/feldspar/{uuid}/index.html`
- If Feldspar iframe shows blank/errors, check:
  1. Bucket is public (`fly storage status <bucket>`)
  2. `PUBLIC_S3_URL` uses `t3.storage.dev` domain
  3. App was actually uploaded (check S3 contents)

## Fly.io New Environment Setup Checklist

When setting up a new Fly.io environment (e.g., `eyra-next-production`), follow these steps:

### 1. Create the Fly App
```bash
fly apps create <app-name> --org eyra
```

### 2. Create Tigris Storage Bucket
```bash
fly storage create --name <app-name>-storage --org eyra --yes
```

### 3. Enable Public Access on Bucket
```bash
fly storage update <app-name>-storage --public --yes
```
Verify with: `fly storage status <app-name>-storage` → should show `Public = True`

### 3b. Create a Private Bucket for Donations
```bash
fly storage create --name <app-name>-donations --org eyra --yes
```
Keep it private: donations must never share the public bucket. Give the app's access key
access to this bucket in the Tigris dashboard (`fly storage dashboard`).

### 4. Set Required Secrets
```bash
# Database
fly secrets set DATABASE_URL="postgres://..." -a <app-name>

# App secrets
fly secrets set SECRET_KEY_BASE="$(mix phx.gen.secret)" -a <app-name>

# CRITICAL: Use t3.storage.dev domain (no hyphens)
fly secrets set PUBLIC_S3_URL="https://<app-name>-storage.t3.storage.dev" -a <app-name>

# Donations go to the private bucket; the app refuses to start when it is the public one
fly secrets set AWS_S3_BUCKET="<app-name>-donations" PUBLIC_S3_BUCKET="<app-name>-storage" -a <app-name>

# Other required secrets
fly secrets set APP_ADMINS="admin@example.com" -a <app-name>
fly secrets set ENABLED_APP_FEATURES="..." -a <app-name>
```

### 5. Attach Tigris Storage to App
The `fly storage create` command should auto-attach, but verify these env vars are set:
- `AWS_ACCESS_KEY_ID`
- `AWS_SECRET_ACCESS_KEY`
- `AWS_ENDPOINT_URL_S3=https://fly.storage.tigris.dev`
- `BUCKET_NAME=<app-name>-storage`

### 6. Deploy the App
```bash
fly deploy -a <app-name> -c fly.<env>.toml
```

### 7. Upload Feldspar Apps
Upload required Feldspar apps through the admin interface. They will be stored in the Tigris bucket under `feldspar/<uuid>/`.

### Common Issues
| Symptom | Cause | Fix |
|---------|-------|-----|
| Feldspar iframe blank/403 | Bucket not public | `fly storage update <bucket> --public` |
| Feldspar iframe blank/403 | Wrong PUBLIC_S3_URL domain | Use `t3.storage.dev` not `fly.storage.tigris.dev` |
| Feldspar iframe CORS errors | Wrong domain format | Use virtual-hosted style: `<bucket>.t3.storage.dev` |

## Load Testing

Artillery-based load tests for the data donation API are located in `core/test/load/`.

### Prerequisites

1. **Create a service user** on the target environment:
   - Email: e.g., `service-loadtest@eyra.local`
   - Set a strong password
   - The service user authenticates via `/api/service/login`

2. **Add the service user to the study's crew**: the donate endpoint only accepts donations from a participant or tester of the assignment, otherwise it returns 403. Add the service user as a tester (`Systems.Crew.Public.apply_member_with_role(crew, user, :tester)`, see `core/test/load/README.md`).

3. **Ensure assignment has storage endpoint**: The target assignment must have a storage endpoint configured for data donations.

4. **Setup load test environment**:
```bash
cd core/test/load
npm run setup  # Installs deps and auto-generates test data files (1MB, 10MB, 100MB, 200MB)
```
Test data files are gitignored and auto-generated as random binary data.

### Running Load Tests

```bash
cd core/test/load

# Set required environment variables
export BASE_URL=https://eyra-next-staging.fly.dev
export SERVICE_EMAIL=service-loadtest@eyra.local
export SERVICE_PASSWORD=your_password
export ASSIGNMENT_ID=4
export FILE_SIZE_MB=1  # Options: 1, 10, 100, 200

# Test configurations
npm run test:quick   # 2 uploads (sanity check)
npm run test:volume  # 320 uploads, use FILE_SIZE_MB=1 or 10
npm run test:large   # 50 uploads x 100MB
npm run test:xlarge  # 10 uploads x 200MB (Phoenix max)
```

### Verification Script

Use the verification script to count files on Fly machines before/after:
```bash
./run-and-verify.sh quick   # Runs test and counts files on all machines
./run-and-verify.sh volume
```

### Test Configurations

| Environment | Uploads | Duration | File Size | Use Case |
|-------------|---------|----------|-----------|----------|
| quick       | 2       | 60s      | any       | Sanity check |
| volume      | 320     | ~2min    | 1-10MB    | Concurrent load |
| large       | 50      | 50s      | 100MB     | Large file handling |
| xlarge      | 10      | 20s      | 200MB     | Max size stress test |

### How It Works

1. Artillery authenticates via `POST /api/service/login` with service user credentials
2. Captures the session cookie from the response
3. Uses the cookie for upload requests to `POST /api/feldspar/donate`
4. Files are stored in the configured storage backend (Tigris or local)

### Troubleshooting

| Issue | Cause | Fix |
|-------|-------|-----|
| 401 Unauthorized | Invalid service credentials | Verify service user exists and password is correct |
| 403 Forbidden | Service user is not in the study's crew | Add it as a tester (see Prerequisites) |
| 413 Payload Too Large | File exceeds Phoenix limit | Use FILE_SIZE_MB=100 or less, check `STORAGE_UPLOAD_MAX_SIZE` |
| Timeout errors | Slow network/processing | Increase timeout in `donate.yml` (default 300s) |
| Files not appearing | Wrong assignment ID | Verify ASSIGNMENT_ID has storage endpoint configured |

## Architecture Overview

This is an Elixir Phoenix LiveView application using a **Systems-based architecture** where functionality is organized into autonomous systems rather than traditional MVC layers.

### MVVM Pattern Implementation

#### Block Architecture: Decoupling ViewBuilder and View
The **Block concept** is the foundation for cleanly decoupling ViewBuilders from Views:

- **ViewBuilder creates block structures**: Returns a `stack` of blocks, each as a tuple `{block_type, block_data}`
- **LiveView defines block render functions**: Each block type maps to a `render_block/2` function
- **Complete separation**: ViewBuilder knows nothing about HTML; LiveView knows nothing about data transformation

```elixir
# ViewBuilder - builds block structures with all necessary data
def view_model(tool, assigns) do
  %{
    stack: [
      {:header, %{
        title: dgettext("eyra-zircon", "import.title"),
        paper_count: count_papers(tool)
      }},
      {:import_section, %{
        stack: [
          {:file_selector, %{placeholder: dgettext(...)}},
          {:prompting_summary, %{
            summary_text: dgettext("eyra-zircon", "found_in_file"),
            summary_buttons: build_summary_buttons(...),
            action_buttons: build_action_buttons(...)
          }}
        ]
      }}
    ]
  }
end

# LiveView - renders blocks without knowing how data was built
def render(assigns) do
  ~H"""
  <%= for {block_type, opts} <- @vm.stack do %>
    <%= render_block(block_type, assign(assigns, block_type, opts)) %>
  <% end %>
  """
end

def render_block(:header, assigns) do
  ~H"""
  <div data-testid="header-block">
    <h1>{@header.title} ({@header.paper_count})</h1>
  </div>
  """
end

def render_block(:prompting_summary, assigns) do
  ~H"""
  <div data-testid="prompting-summary-block">
    <Text.body>{@prompting_summary.summary_text}</Text.body>
    <Button.dynamic_bar buttons={@prompting_summary.summary_buttons} />
  </div>
  """
end
```

#### ViewBuilder Responsibilities (View Model Layer)
ViewBuilders are responsible for:
- **Block Structure Creation**: Building the `stack` of blocks with their data
- **Data Transformation**: Converting raw model data into view-ready structures
- **Presentation Logic**: All display-related decisions (what blocks to show, in what order)
- **Internationalization**: All `dgettext`/`dngettext` calls for UI text and labels
- **Conditional Display**: Determining which blocks should be included in the stack
- **Data Aggregation**: Combining multiple data sources into block data structures
- **UI State Management**: Managing pagination, filtering, sorting states within block data
- **Button/Action Configuration**: Defining button faces, events, and enabled states

ViewBuilders should NOT:
- Make database queries (use Public API or pass preloaded data)
- Handle user events (that's the LiveView's responsibility)
- Contain HTML markup (that belongs in the render_block functions)
- Manage process state or signals
- Know about specific HTML structure or CSS classes

#### LiveView Responsibilities (View Layer)
LiveViews are responsible for:
- **Block Rendering**: Defining `render_block/2` functions for each block type
- **HTML Markup**: All HTML structure and CSS classes
- **Event Handling**: Processing user interactions (clicks, form submissions)
- **Process State**: Managing socket assigns and LiveView lifecycle
- **Signal Integration**: Responding to system signals and updates
- **Modal/Navigation**: Presenting modals and handling navigation
- **Block Iteration**: Iterating through the stack and calling appropriate render functions

Benefits of Block Architecture:
- **Clean Separation**: ViewBuilder handles all logic; LiveView handles all presentation
- **Testability**: ViewBuilders can be tested without LiveView; render functions are simple
- **Reusability**: Block render functions can potentially be shared across LiveViews
- **Maintainability**: Changes to logic don't affect rendering; changes to HTML don't affect logic
- **Future Evolution**: Foundation for eventual general rendering engine with declarative block stacking

### Core Architecture Components

#### Systems (`mica/systems/`, `next/systems/`)
- **Autonomous modules** containing complete functionality (models, views, logic, routes)
- Each system has optional **features** indicated by files starting with underscore:
  - `_public.ex` - Public API for other systems
  - `_private.ex` - Internal implementation details
  - `_queries.ex` - Database queries and data access
  - `_presenter.ex` - View model presentation logic
  - `_routes.ex` - Phoenix routing for web endpoints
  - `_switch.ex` - Signal routing and event handling
  - `_assembly.ex` - System component assembly
  - `_plug.ex` - HTTP request processing

#### Frameworks (`mica/frameworks/`)
- **Concept** - Core system abstractions and behaviors
- **Fabric** - LiveView and component utilities (deprecated, being replaced by LiveNest)
- **GreenLight** - Authorization and permissions system
- **Pixel** - UI component library (buttons, forms, cards, etc.)
- **Signal** - Inter-system communication bus
- **Utility** - Common helper modules

##### Pixel Component Testing Convention
All Pixel components (Button, Text, etc.) should support the `data-testid` attribute for testing purposes:

**Button.dynamic:**
```elixir
<Button.dynamic {@button} data-testid="my-button" />
```

**Text components:**
```elixir
<Text.title1 data-testid="my-title">Content</Text.title1>
<Text.body data-testid="my-body">Content</Text.body>
```

**Button Implementation rule:** The `data-testid` attribute must be applied at the **Action** level (in `button_action.ex`), not at the Button.dynamic level. This ensures:
- The testid is on the actual interactive element (`<a>`, `<button>`, or clickable `<div>`)
- Disabled buttons have the testid on their wrapper
- Each action type (send, http_get, redirect, etc.) correctly handles testids according to its HTML semantics

**Text Implementation rule:** The `data-testid` attribute is applied to the outermost `<div>` wrapper of each text component.

**When adding new components or action types:**
1. Always include: `attr(:"data-testid", :string, default: nil)`
2. Apply to the outermost element: `<div ... data-testid={@"data-testid"}>`
3. For conditional rendering, apply to both branches
4. Document the convention in the component's `@moduledoc`

#### LiveNest Framework
- **LiveNest** - Modern replacement for Fabric framework
- Internally created Elixir dependency for LiveView utilities
- Designed as open-source framework for broader community use
- Handles LiveView component composition and state management

#### File Naming Conventions
- `*_model.ex` - Ecto schemas and data models
- `*_form.ex` - Form components for data input
- `*_view.ex` - Display components
- `*_page.ex` - LiveView pages
- `*_controller.ex` - Phoenix controllers

### Key Systems
- **Account** - User management, authentication, profiles
- **Assignment** - Research assignments and workflows
- **Project** - Project management and organization
- **Storage** - File storage backends (builtin, AWS, Azure, Yoda)
- **Graphite** - Benchmarking and leaderboards
- **Pool** - Participant pools for studies
- **Crew** - Task management and collaboration
- **Budget** - Financial management and rewards

#### Next Generation Knowledge Systems (Human-AI Collaboration → Global Knowledge Democracy)
These systems form a sophisticated **human-AI collaboration platform** that evolves into a **global knowledge democracy**:

- **Annotation** - Human-readable knowledge layer → Open global knowledge platform
  - **Infinite Flexibility**: Annotations can connect to knowledge graph in indefinite ways
  - **Recipe Organization**: Structured patterns define meaningful knowledge arrangements
  - **Global Commitment**: Natural language knowledge committed to immutable blockchain
  - **Third-Party APIs**: Open access for external developers to build knowledge applications

- **Ontology** - Formal knowledge layer → Open semantic infrastructure
  - Stores AI-formalized concepts, predicates, and logical structures
  - Continuously evolves through AI processing of human annotations
  - **Global Truth Infrastructure**: Immutable blockchain for consensus-validated formal knowledge
  - **Open Semantic APIs**: Third-party access to formal knowledge for innovation ecosystem

- **Onyx** - Human-AI collaboration interface → Public knowledge browser
  - Visual platform for validating AI-synthesized knowledge
  - Real-time visualization of knowledge formalization process
  - **Future**: Tools for citizens to "surf" the state-of-art of science
  - **Democratic Science**: Transform how society accesses scientific knowledge

- **Zircon** - Foundational knowledge population tool → Universal research platform
  - **Primary Knowledge Seeder**: First tool to populate the Annotation/Ontology layers
  - **Universal Research Tool**: Systematic review needed by every researcher
  - **Knowledge Graph Builder**: Transforms literature reviews into formal knowledge
  - **Future**: Foundation for additional research tools populating global knowledge base

### Signal Architecture
Systems communicate through the **Signal framework** for loose coupling:
- Child systems communicate with parents only through Signal
- Direct function calls between systems are discouraged
- Signals are dispatched for state changes and events
- Each system can have a `_switch.ex` to handle incoming signals

### Authorization
Uses **GreenLight** framework with hierarchical permissions:
- Tree-based authorization nodes
- Role assignments at different levels
- Permission inheritance through the tree structure

### Database
- PostgreSQL with Ecto ORM
- Migrations in `/priv/repo/migrations/`
- Models use `use Mica, :model` for common functionality
- **Deferred-drop pattern**: when removing a `field(...)` from a schema, the DB column can stay behind and be dropped in a follow-up migration once the risk of any lingering reader has passed. Append a row to `core/docs/schema-deprecations.md` in the same PR so the debt is tracked.

### Frontend
- Phoenix LiveView for reactive UI
- Tailwind CSS for styling
- Custom JavaScript hooks in `/assets/js/`
- Component library in `mica/frameworks/pixel/components/`

### Testing
- Uses ExUnit with custom test cases:
  - `Mica.DataCase` for database tests
  - `MicaSaasWeb.ConnCase` (Self's suite, `mica_saas/test`) and `NextWeb.ConnCase` (`next/test`) for controller/LiveView tests; Mica's own tests (`mica/test`) need no router or endpoint (credo check `MicaTestNeedsNoSaas`)
- Factory functions in `Mica.Factories` and system-specific factories
- Mocking with Mox for external dependencies
- Signal testing with `Frameworks.Signal.TestHelper`

## Development Guidelines

### 🚨 CRITICAL ELIXIR RULE #1: PATTERN MATCH AT FUNCTION BOUNDARIES 🚨

**Destructure data at function heads. Don't pull fields out with dot notation inside the body when they're part of the function's contract.**

The goal is twofold:
1. **Fail at the gate.** A wrong-shaped input crashes at the function head with a clear `FunctionClauseError`, not three calls deep with a confusing `nil` or `KeyError`.
2. **Document the contract.** The function signature shows exactly what shape the function depends on — readers don't need to scan the body to find out.

```elixir
# ✅ Pattern match in the function head
def view_model(%{entries: entries, reference_file: %{file: %{name: filename}}}, assigns) do
  process_entries(entries)
  create_description(filename)
end

def handle_event("click", _params, %{assigns: %{model: %{status: status}}} = socket) do
  handle_status(status)
end

# ❌ Dot notation hides what the function needs
def view_model(session, assigns) do
  filename = session.reference_file.file.name
  entries = session.entries
end
```

**When the rule applies strictly:**
- Function entry, especially when destructuring deep or nested shapes.
- Any field you use for *logic* (dispatch keys, control flow, downstream calls).
- Anywhere you'd otherwise traverse `a.b.c.d` — the depth is a signal.

**When pragmatism wins:**
- Single-field reads in log strings (`"payout #{payout.id} failed"`) when the struct is already pattern-matched at the head.
- Truly local, single-use property access where pattern matching would add ceremony without adding clarity.

**Rule of thumb:** if removing the dot access would make the function's contract more visible to a future reader, pattern-match. If it would only add noise, leave it.

### Elixir Style Rules
- **No alias grouping** - Each alias on separate line
- **Always alias Systems modules** - Use `alias Next.Systems.Paper` then `Paper.Model`, never `Next.Systems.Paper.Model` directly in code
- Prefer single system alias: `alias Systems.Account` then use `Account.Model`
- Follow existing naming patterns and file structures
- **Prefer subfunctions over comments** - When a function is long or needs extensive comments, split it into smaller, well-named functions instead. Function names should be self-documenting and eliminate the need for comments explaining what the code does.
- **Function clause grouping** - All function clauses with the same name and arity must be grouped together. Elixir requires this for pattern matching to work correctly.

```elixir
# ✅ Correct - same name/arity clauses grouped together
def process_data(string) when is_binary(string), do: {:string, string}
def process_data(list) when is_list(list), do: {:list, list}
def process_data(string, opts) when is_binary(string), do: {:string, string, opts}

# ❌ Incorrect - will cause compiler warning
def process_data(string) when is_binary(string), do: {:string, string}
def process_data(string, opts) when is_binary(string), do: {:string, string, opts}  # Wrong: different arity mixed in
def process_data(list) when is_list(list), do: {:list, list}  # Wrong: same arity separated
```

- **Pattern matching enforcement** - This rule is so critical it's been moved to the top as CRITICAL RULE #1. Always pattern match in function heads. Never use dot notation to access nested data.

### Testing Patterns
- Use associations over foreign keys in tests
- Always preload associations before asserting
- Use factory functions for test data creation
- Test both positive and negative cases

### Signal Usage
- Use Signal for inter-system communication
- Document all signals a system sends/receives
- Implement proper error handling for signals
- Test signal handlers in isolation

### System Development
- Keep systems autonomous and loosely coupled
- Use appropriate system features (`_public.ex`, `_queries.ex`, etc.)
- Follow existing patterns for models, forms, views, and pages
- Implement proper authorization using GreenLight

## SaaS selection
The build composes one SaaS on Mica:
- `BUNDLE=next` (default) or `BUNDLE=self` picks the SaaS config that `config/config.exs` imports: `next/config/config.exs` or `mica_saas/config/config.exs`. Each sets `config :mica, saas: Next.SaaS` or `MicaSaas.SaaS`. Mica reads it at runtime only: `Mica.SaaS.validate!/0` checks and caches the composition at boot. Mix doesn't see a change of `BUNDLE`, so the SaaS config may only hold config that is read at runtime (`next/test/config/bundle_config_test.exs`); switching `BUNDLE` recompiles nothing.
- The SaaS module (`next/lib/saas.ex`, `mica_saas/lib/saas.ex`) lists its systems and carries the SaaS-level config: its router and endpoint, start pages, menus, title, signed-in pages, the paths of its sign-in pages that Mica links to, feature flag defaults.
- Each SaaS has its own router, `NextWeb.Router` or `MicaSaasWeb.Router`: Mica's pipelines (`MicaWeb.Pipelines`), the routes of its systems (`Mica.SaaS.Routes`) and Mica's other routes (`MicaWeb.BaseRoutes`), in an order it writes itself. Mica has no router; Mica code reaches it only through `Mica.SaaS.router()`.
- Each SaaS has its own endpoint, `NextWeb.Endpoint` or `MicaSaasWeb.Endpoint`, built with `use MicaWeb.Endpoint`, which plugs its router. Its build-time config is in `<saas>/config/endpoint.exs`, which every build imports for both SaaSes; `config/runtime.exs` sets its port and, on a deployment, its URL and secret. Mica code reaches it only through `Mica.SaaS.endpoint()`.
- A SaaS's own systems live in `<saas>/systems/`, e.g. `next/systems/account/` (`Next.Systems.Account.System`) with the sign-in pages that shadow Mica's (`override_routes/0`).
- Tests take `BUNDLE` only, one suite per run. `mix test` runs Mica's own suite, `mica/test`, with no SaaS: on a composition of Mica's systems (`Mica.SaaS.put_composition(systems: Mica.Systems.all())` in its test helper), with no SaaS module, router or endpoint, where every `Mica.SaaS` callback raises. `BUNDLE=next mix test` runs Next's suite, `next/test`, and `BUNDLE=self mix test` Self's, `mica_saas/test`, each against its own router and endpoint. Run Self's server with `BUNDLE=self MIX_ENV=dev`.

## Build Warning Fix Rule
**CRITICAL**: When fixing compiler warnings, ALWAYS target the **exact line numbers** specified in the warning message. Never use find-and-replace-all approaches. Be surgical and precise - fix only the problematic lines mentioned in the compiler output.

Example:
```
warning: variable "html" is unused
  │
50 │       {:ok, view, html} = live_isolated(conn, Screening.ImportView, session: session)
  │                   ~~~~
```
Fix ONLY line 50, not all occurrences of similar patterns in the file.

## Test Fixing Workflow
When the user asks to fix multiple failing tests:
1. **Run all tests first** to get current state of failures
2. **Create a todo list** with all failing tests
3. **Present the list** to the user and ask which one to fix
4. **Fix one test at a time** based on user selection
5. **Mark as completed** in todo list after fixing
6. **Re-evaluate failures** when requested - run tests again and update the list
7. **Never assume** which test to fix - always ask the user to choose

## Block Architecture Pattern

### Vision: Page as Stack of Blocks
**Long-term Vision**: A general rendering engine that stacks reusable blocks, where pages become declarative configurations of composable block components. This would enable:
- **Declarative Page Composition**: Pages defined as ordered lists of block configurations
- **Reusable Block Library**: Shared blocks across different LiveViews and systems
- **Dynamic Layout Engine**: Runtime composition and reordering of blocks
- **Configuration-Driven UI**: Pages built through data rather than hardcoded templates

**Current Approach**: Start with blocks tightly coupled to LiveViews as a foundation for this larger vision.

### Block vs Section Terminology
- **Block** = Technical, implementation-focused, granular component for developers
- **Section** = User-facing, semantic grouping concept for end users
- A Section can contain multiple Blocks
- A Block can be fine-grained or coarse-grained
- A Block can be a Section, but a Section is not always a Block
- Blocks are not necessarily noticeable to users as separate entities

### Block Function Components
Use atoms in ViewBuilder to define blocks, with LiveView mapping to render functions:

**ViewBuilder defines self-contained blocks:**
```elixir
def view_model(data, _assigns) do
  blocks = [
    {:header, %{
      title: "Page Title",
      user: current_user
    }},
    {:content, %{
      data: processed_data,
      layout: :grid,
      empty_message: "No data available"
    }},
    {:actions, %{
      buttons: action_buttons
    }}
  ]

  %{blocks: blocks}  # Only blocks needed in view model
end
```

**LiveView renders self-contained blocks:**
```elixir
def render(assigns) do
  ~H"""
  <div class="main-view" data-testid="main-view">
    <%= for {block_type, block_assigns} <- @vm.blocks do %>
      <%= render(block_type, Map.merge(assigns, block_assigns)) %>
    <% end %>
  </div>
  """
end

def render(:header, assigns) do
  ~H"""
  <div data-testid="header-block">
    <h1>{@title}</h1>
    <span>{@user.displayname}</span>
  </div>
  """
end

def render(:content, assigns) do
  ~H"""
  <div data-testid="content-block" class={@layout}>
    <%= if Enum.empty?(@data) do %>
      <p>{@empty_message}</p>
    <% else %>
      <%= for item <- @data do %>
        <div>{item.name}</div>
      <% end %>
    <% end %>
  </div>
  """
end

def render(:actions, assigns) do
  ~H"""
  <div data-testid="actions-block">
    <Button.dynamic_bar buttons={@buttons} />
  </div>
  """
end
```

### When to Use Block Components
- **DO** use blocks for complex, multi-section pages that benefit from composition
- **DON'T** force blocks for simple single-purpose views
- **DO** keep blocks tightly coupled to their parent LiveView when appropriate
- **DON'T** always move blocks to system-level `_html.ex` files
- **DON'T** always add blocks as components to Pixel framework
- **CONSIDER** blocks as an intermediate step between inline rendering and full componentization

### Flexible Block Architecture
Support both patterns based on complexity:

**Simple views**: Use direct vm properties
```elixir
# ViewBuilder for simple case
%{
  title: "Simple Page",
  data: processed_data,
  buttons: action_buttons
}

# LiveView renders directly
def render(assigns) do
  ~H"""
  <div>
    <h1>{@vm.title}</h1>
    <div>{render_data(@vm.data)}</div>
    <Button.dynamic_bar buttons={@vm.buttons} />
  </div>
  """
end
```

**Complex views**: Use block composition
```elixir
# ViewBuilder with blocks for complex layouts
%{
  user_name: current_user.name,  # Shared across blocks
  blocks: [
    {:header, %{title: "Complex Page"}},
    {:content, %{data: processed_data}},
    {:actions, %{buttons: action_buttons}}
  ]
}

# Blocks can access both vm and block_assigns
def render_block(%{block: :header, vm: vm} = assigns) do
  ~H"""
  <div>
    <h1>{@title}</h1>
    <span>Welcome {vm.user_name}</span>  <!-- From vm -->
  </div>
  """
end
```

### Block Naming in Tests
Use `data-testid="*-block"` for technical implementation components:
```elixir
assert view |> has_element?("[data-testid='errors-block']")
assert view |> has_element?("[data-testid='content-block']")
```

### Block Component Benefits
- **Maintainability**: Easier to read and modify complex render functions
- **Testability**: Individual blocks can be tested in isolation
- **Reusability**: Blocks can be reused within the same LiveView
- **Encapsulation**: Keep related rendering logic together
- **Flexibility**: Intermediate step between monolithic render and full componentization
- **Future-Proof**: Foundation for eventual general rendering engine

### Evolution Path: From Coupled to Composable
1. **Phase 1 (Current)**: Atom-based block configuration with LiveView mapping
2. **Phase 2**: Extract render functions to BlockFactory modules
3. **Phase 3**: Block registry and cross-system block sharing
4. **Phase 4**: General rendering engine with declarative block stacking

Example future vision:
```elixir
# Current: ViewBuilder defines block types
blocks = [
  {:header, %{title: @title, user: @user}},
  {:content, %{data: @data, layout: :grid}},
  {:actions, %{buttons: @buttons}}
]

# Future: Cross-system block factory
def render_block_by_type(:header, assigns),
  do: Systems.Common.BlockFactory.render_header_block(assigns)
```

## Block Configuration
- **Use vm properties directly into the block assigns**

## Signal Framework Patterns and Best Practices

### Understanding Signal Architecture
The Signal framework provides event-driven communication between systems, but has important characteristics to understand:

#### Process Isolation
- **Signals are process-specific**: Signal handlers configured with `Process.get/put` only affect the current process
- **LiveView processes are separate**: Each LiveView runs in its own process and doesn't inherit test signal isolation
- **Database transactions may use different processes**: Operations within `Repo.transaction` may run in connection pool processes

#### Multi Operations and Signal Keys
```elixir
# ✅ CORRECT: Multi operation name matches expected signal key
multi
|> Multi.update(:paper_reference_file, changeset)
|> Signal.Public.multi_dispatch({:paper_reference_file, :updated})

# ❌ WRONG: Operation name doesn't match expected key
multi
|> Multi.update(:archive_file, changeset)  # Creates :archive_file key
|> Signal.Public.multi_dispatch({:paper_reference_file, :updated})  # Handler expects :paper_reference_file
```

#### Composable Multi Functions with Signals
```elixir
# Create reusable Multi-based functions
def multi_archive_reference_file(multi, reference_file_id) do
  reference_file = Repo.get!(Paper.ReferenceFileModel, reference_file_id)

  multi
  |> Multi.update(:paper_reference_file,
      Paper.ReferenceFileModel.changeset(reference_file, %{status: :archived}))
  |> Signal.Public.multi_dispatch({:paper_reference_file, :updated},
      name: :dispatch_archive_signal)  # Unique name to avoid conflicts
end

# Compose multiple operations atomically
def abort_import!(session) do
  Multi.new()
  |> Paper.Public.multi_abort_import_session(session)
  |> Paper.Public.multi_archive_reference_file(session.reference_file_id)
  |> Repo.transaction()
end
```

#### Signal Dispatch Best Practices
1. **Always use unique operation names** when calling `multi_dispatch` multiple times
2. **Handle unhandled signals gracefully**:
```elixir
# In Signal.Public.multi_dispatch
case dispatch(signal, message) do
  :ok -> {:ok, message}
  {:error, :unhandled_signal} ->
    # Don't fail transaction for unhandled signals
    {:ok, message}
  error -> error
end
```

3. **Order matters for database operations**: Archive/update data BEFORE dispatching signals that trigger view updates

#### Signal Chaining
Signals can chain through `{:continue, key, value}`:
```elixir
def intercept({:paper_reference_file, :updated}, message) do
  # Process and continue with new signal
  {:continue, :zircon_screening_tool, tool}
end
# This triggers {:zircon_screening_tool, {:paper_reference_file, :updated}}
```

#### Common Signal Patterns
```elixir
# Standard CRUD signals
{:model_name, :created}
{:model_name, :updated}
{:model_name, :deleted}

# Status change signals
{:paper_ris_import_session, :parsing}
{:paper_ris_import_session, :processing}
{:paper_ris_import_session, :prompting}
{:paper_ris_import_session, :aborted}

# View update signals
{:embedded_live_view, ModuleName}
{:page, ModuleName}
```

### Debugging Signals
- Use logging to trace signal flow: Signals log with blue ANSI color
- Check for "Unhandled signal" warnings in logs
- Verify Multi operation names match expected signal message keys
- Remember signals cross process boundaries - test isolation may not work as expected

## Debugging Approach for Bug Fixes

When trying to fix a bug, you have two options:

### Option 1: Create a Failing Test (Preferred)
Create a test that reproduces the edge case and fails, with debug logging to understand the issue:
```elixir
test "abort clears file in empty prompting case", %{conn: conn, tool: tool} do
  # Setup the exact edge case
  import_session = Factories.insert!(:paper_ris_import_session, %{
    phase: :prompting,
    entries: [],  # Empty results - the edge case
    errors: []
  })

  IO.puts("Initial state: #{inspect(import_session)}")

  # Call the function that should work
  Zircon.Public.abort_import!(import_session)

  # Add debugging to see what actually happened
  updated_file = Repo.get!(Paper.ReferenceFileModel, file_id)
  IO.puts("File status after abort: #{updated_file.status}")

  # This assertion should fail if bug exists
  assert updated_file.status == :archived
end
```

### Option 2: Add Debug Logging for Browser Testing
If it's absolutely impossible to make a test case (e.g., complex LiveView interactions), add debug logging and ask the user to run in the browser:
```elixir
def abort_import!(session) do
  IO.puts("\n=== ABORT_IMPORT! DEBUG ===")
  IO.puts("Session: #{inspect(session)}")
  IO.puts("Phase: #{session.phase}")
  IO.puts("Entries: #{inspect(session.entries)}")

  result = Multi.new()
  |> Paper.Public.multi_abort_import_session(session)
  |> Paper.Public.multi_archive_reference_file(session.reference_file_id)
  |> Repo.transaction()

  IO.puts("Transaction result: #{inspect(result)}")

  case result do
    {:ok, changes} ->
      IO.puts("Success! Changes: #{inspect(Map.keys(changes))}")
      :ok
    {:error, operation, error, _} ->
      IO.puts("FAILED at #{operation}: #{inspect(error)}")
      raise "Failed to abort import: #{inspect(error)}"
  end
end
```

Then ask: "Can you test this in the browser and share the logs?"

### Important: Always Try Option 1 First
- Tests are repeatable and catch regressions
- Tests can be debugged more easily
- Tests document the expected behavior
- Only resort to browser debugging when test environment truly can't reproduce the issue
- the difference between ! and non-! functions
- everything for setting up a testing file for isolated testing a live view
- memorize what you learned about this simple single pupose functions