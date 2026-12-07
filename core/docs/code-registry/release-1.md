# code-registry, release 1: deploy notes and rollback

Release 1 of the code-registry data migration (`docs/nova-migration/plan.md`, step code-registry). No user-visible change: no user-facing code reads the new columns yet; only the integrity check (`Mica.Registry.Integrity`) does.

## What the release does

Four migrations run in the deploy's `Run migrations` step, on one node, from the new release (devops `roles/deployartifact`). Each runs in its own transaction. By then the deploy has already linked the new release as `current` on every node (see "If a registry migration fails"). In this order:

| Migration | What | Lock |
|---|---|---|
| `20261127090000_add_registry_refs` | adds `tool_refs.tool_type`/`tool_id` and `project_items.item_type`/`item_id`, nullable | brief ACCESS EXCLUSIVE, catalogue only; `lock_timeout` 5 s |
| `20261127090100_sync_registry_refs` | the `registry_sync` trigger on both tables, which keeps the new columns equal to the per-type columns on every write | brief |
| `20261127090200_backfill_registry_refs` | fills the new columns. It refuses to run if a row sets two per-type columns. A row that sets none gets the reserved type `none` (6 tool refs on production, 17 Nov) | row locks for the length of one `UPDATE` per table |
| `20261127090300_constrain_registry_refs` | the `*_required` checks and three unique indexes, in one transaction | ACCESS EXCLUSIVE on both tables until it commits; needs the application and other writers stopped (see "Before the deploy") |

At production size (1,751 tool refs, 1,157 project items) every statement takes well under a second.

## Before the deploy

- The production-copy rehearsal has passed (`run-rehearsal.sh 1`, kept by the Nova migration project, thread t-0047). It ran the earlier, non-transactional form of `20261127090300` (`NOT VALID` then `VALIDATE`, indexes built `CONCURRENTLY`); the transactional form was checked on a local test database only (see "Rollback").
- The release goes out at the merge moment agreed with Next.
- The application on both nodes and every other writer are stopped before the deploy's migrations run, and stay stopped until the deploy's restart starts the new release. The deploy doesn't stop them itself (devops `roles/deployartifact`: link `current`, migrate, restart); the Release Manager's supervised stop/start runbook does. `20261127090300` locks `tool_refs` and `project_items` until it commits and sets no `lock_timeout`, so any session that still holds a lock on either table makes it wait.

## After the deploy

1. Run the verification query read-only on production: `core/docs/code-registry/registry-verify.sql`.
   - The four lines of the first query are `0`.
   - In the second query, `tool_type | none` is `6` (or whatever count the production shape query gave), and the other counts match.
2. To run the daily integrity check (`registry_integrity`, 03:30 UTC): add `registry_integrity` to `ENABLED_OBAN_PLUGINS` on each deployment.
   - The check only reports, as an error log when a reference doesn't hold. It never removes anything.
   - The same check by hand: `mix mica.registry.check`.

## If a registry migration fails

Each migration runs in one transaction, so a failed one leaves nothing behind and is not recorded; the migrations before it stay. Ecto stops at the first failure, so the migrations after it don't run either. A rerun runs the failed migration again from the start.

**Production is down.** The application was stopped for the deploy, and a failed migration stops the deploy before its restart, so no node runs until someone acts. The deploy has already linked the new release as `current` on every node (devops `master`, `ansible/roles/deployartifact/tasks/deploy.yml`), and `next.service` starts `current/bin/core`: starting the service by hand would run the new release on a database without its later migrations. This holds for a failed migration anywhere in the deploy, not only these.

- Check read-only on every node: `readlink /home/next/current`.
- First bring the application back: deploy the previous release again with `force`. Its migrate does nothing, because Ecto only runs migration files that aren't recorded yet, and its restart starts it. The migrations that did commit stay; the previous release runs on the registry ones (see "Rollback", step 1).
- Then find and resolve the cause (below), and deploy the release again with `force`, with the application and other writers stopped as for the first deploy. Without `force` an already extracted release skips the migrations and the restart (devops `deploy.yml`). The failed migration runs again from the start.

**Locks.** If a migration seems stuck, look read-only at `pg_stat_activity` and `pg_locks`. Don't kill the ansible or ssh client: its database backend keeps waiting and holds its locks. Cancelling a backend (`pg_cancel_backend`) is a production action: Nova's call and Melle's go. A cancelled migration rolls back like a failed one.

**Find the cause** (read-only): a check fails on a row without a type (the first query of `registry-verify.sql`); a unique index fails on duplicates:

```sql
SELECT 'tool_refs', tool_type, tool_id::text, count(*) FROM tool_refs WHERE tool_id IS NOT NULL GROUP BY 2, 3 HAVING count(*) > 1
UNION ALL
SELECT 'project_items', item_type, item_id::text, count(*) FROM project_items WHERE item_id IS NOT NULL GROUP BY 2, 3 HAVING count(*) > 1
UNION ALL
SELECT 'storage per node', 'storage_endpoint', node_id::text, count(*) FROM project_items WHERE item_type = 'storage_endpoint' GROUP BY 3 HAVING count(*) > 1;
```

Resolving such rows is Nova's call; this note doesn't say how.

## Rollback

Two steps; in most cases the first is enough.

1. **Revert the code.** Redeploy the previous release. No user-facing code reads the new columns, and the trigger keeps filling them underneath, so the old behaviour is back at once.
2. **If the database must go back too,** stop the application and other writers first, as for the deploy (the Release Manager's runbook), and keep them stopped until the downs are done. Then take the four migrations down one by one with `Ecto.Migrator.down/4`, in reverse order: the checks and indexes first, then the trigger, then the columns. Each down locks its tables until it commits.

   Run it with the M39 release's own `bin/core`, not `current/bin/core`. After step 1, `current` is the previous release, which doesn't contain these four migration files: the command then stops on `Code.LoadError … enoent` before it changes anything. Run it on web-01 as the `next` user, with the environment the deploy's release commands use (`/home/next/etc/release.env`, which the deploy writes on web-01 only). `<M39 release>` is the M39 directory under `/home/next/releases/`.

   ```sh
   set -a && . /home/next/etc/release.env && set +a
   /home/next/releases/<M39 release>/bin/core eval '
   Application.load(:mica)
   dir = Application.app_dir(:mica, "priv/repo/migrations")

   Ecto.Migrator.with_repo(Mica.Repo, fn repo ->
     for file <- ~w(20261127090300_constrain_registry_refs 20261127090200_backfill_registry_refs
                    20261127090100_sync_registry_refs 20261127090000_add_registry_refs) do
       [{module, _}] = Code.require_file(file <> ".exs", dir)
       result = Ecto.Migrator.down(repo, String.to_integer(binary_part(file, 0, 14)), module)
       true = result in [:ok, :already_down]
       IO.puts("#{file}: #{result}")
     end
   end)'
   ```

   - **Never use `Mica.Release.rollback(Mica.Repo, 20261127090000)`** (a rollback `to:` a version) once any later migration exists: it takes down every migration from that version on, across all migration paths. Milestone 39 ships five later ones in the same deploy (`20261201120000`, `20261202120000`, `20261202140000`, `20261202170000`, `20261202190000`), so for M39 it would also drop `alliances`, `alliance_launches`, `alliance_results`, `pool_researchers`, `alliance_tools.alliance_id` and `questionnaire_id`, `users.profiles`, `users_tokens.sign_in_method`, and `transactions.license_id` and `org_membership_id`.
   - The command can run again after a partial failure: a migration that is already down prints `already_down` and the next one goes on.
   - The trigger is dropped before the columns: a write between the two would otherwise fail on the missing columns.
   - The backfill's down does nothing, because dropping the columns removes what it wrote.
   - All four downs were rehearsed on a copy of production-shaped data: up, down, up. That rehearsal ran the earlier `:ok = …` form and the earlier, non-transactional `20261127090300`. The command above (with `already_down`) was checked with `mix run` on a local test database with all nine M39 migrations on 7 Dec: four `ok`, the five later versions kept, then a second run in a fresh VM gave four `already_down`.
   - On 7 Dec (Next t-0670) the command ran verbatim as `bin/core eval` in a local `MIX_ENV=prod` release built from this branch, against a local database that release had migrated with `Mica.Release.migrate()`: four `ok`, the five later versions kept, the columns gone; a second run gave four `already_down`. With the migration files of `master` (the M38 release) in place of the release's own, it stopped on `Code.LoadError … 20261127090300_constrain_registry_refs.exs … enoent`. Not run on production or its copy.
   - The transactional `20261127090300` was checked with `mix run` on a local test database with all M39 migrations on 7 Dec (Next t-0670). Its up gave the same two validated checks and three valid indexes as the earlier form (`pg_get_constraintdef`, `pg_get_indexdef`). Its down by version removed them and kept the five later versions. Through `Mica.Release.migrate()`, with duplicate tool refs the up failed on the first unique index, and with two storage items on one node on the last; both times neither check nor any index was left and the version was not recorded. With clean data it then migrated.
