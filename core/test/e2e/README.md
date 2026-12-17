# E2E Tests

Playwright-based end-to-end tests for the Next platform.

## Environment Variables

Configure these in Infisical per environment:

| Variable | Required | Description |
|----------|----------|-------------|
| `E2E_BASE_URL` | Yes | Base URL of the environment (e.g., `https://eyra-next-dev.fly.dev`) |
| `E2E_RESEARCHER_EMAIL` | For `panl_study_advert` | Test researcher account email |
| `E2E_RESEARCHER_PASSWORD` | For `panl_study_advert` | Test researcher account password |
| `E2E_DONATE_ASSIGNMENT_PATH` | For `donate` | Assignment affiliate path (e.g., `/a/GAyz7L`) |
| `E2E_DONATE_DATA_SOURCE` | No | Data source type, defaults to `tiktok` |

## Running Tests

### With Infisical

```bash
cd core/test/e2e

# Run all tests against dev
infisical run --projectId="Next E2E" --env=dev -- npx playwright test

# Run specific test
infisical run --projectId="Next E2E" --env=dev -- npx playwright test panl_study_advert.spec.ts

# Run headed (visible browser)
infisical run --projectId="Next E2E" --env=dev -- npx playwright test --headed

# Run with specific browser
infisical run --projectId="Next E2E" --env=dev -- npx playwright test --project=chromium
```

### Manual (with env vars)

```bash
E2E_BASE_URL=https://eyra-next-dev.fly.dev \
E2E_RESEARCHER_EMAIL=test@example.com \
E2E_RESEARCHER_PASSWORD=secret \
npx playwright test
```

## Test Accounts Setup

### Researcher Account

Create a verified researcher account on each environment:

```bash
fly ssh console -a <app> -C '/opt/app/bin/core rpc "
  {:ok, user} = Systems.Account.Public.register_user(%{
    email: \"test-researcher@eyra.co\",
    password: \"YourSecurePassword\"
  })
  now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
  user
  |> Ecto.Changeset.change(%{confirmed_at: now, creator: true})
  |> Mica.Repo.update!()
  Systems.License.Public.grant(user, :publish, Systems.License.Public.end_date(:year_1))
"'
```

### PaNL Pool

Ensure the PaNL pool exists:

```bash
fly ssh console -a <app> -C '/opt/app/bin/core rpc "
  Systems.Pool.Assembly.get_or_create_panl()
"'
```

## Tests

`/api/e2e/setup` (called by `global-setup.ts`) provides the accounts and studies; on dev it needs `e2e-admin@eyra.co` to match `APP_ADMINS`.

| Test | Description |
|------|-------------|
| `donate.spec.ts` | Data donation flow via Feldspar; the project's Data card then lists the participant |
| `panl_onboarding.spec.ts` | PaNL participant signup and onboarding |
| `licenses.spec.ts` | Support gives Publish, the researcher publishes; switched off, publishing is refused |
| `pay_in.spec.ts` | Without institute and Pay-in, Add participants shows both reasons; with them the pay-in form opens |
| `pool_researchers.spec.ts` | The Panl pool's manager invites a researcher, who then gets the Panl study; removed, it's gone |
| `announcements.spec.ts` | Support publishes an announcement to themselves; unread on the Desktop until opened; copy as new |
| `research_institute.spec.ts` | Support marks a research institute and adds a member, shown with who added them |
| `panel_import.spec.ts` | An Eyra study imports panel members from a `sub,label` CSV; the progress export lists the subs (needs the "Test survey host" in the Eyra organisation, else skips) |
