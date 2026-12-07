# code-registry, release 1: deploy notes and rollback

Release 1 of the code-registry data migration (`docs/nova-migration/plan.md`, step code-registry). No user-visible change: no user-facing code reads the new columns yet; only the integrity check (`Mica.Registry.Integrity`) does.

## What the release does

Four migrations run in the deploy's `Run migrations` step, on one node, from the new release (devops `roles/deployartifact`). Each runs in its own transaction. By then the deploy has already linked the new release as `current` on every node (see "If a registry migration fails"). In this order:

| Migration | What | Lock |
|---|---|---|
| `20261127090000_add_registry_refs` | adds `tool_refs.tool_type`/`tool_id` and `project_items.item_type`/`item_id`, nullable | brief ACCESS EXCLUSIVE, catalogue only; `lock_timeout` 5 s |
| `20261127090100_sync_registry_refs` | the `registry_sync` trigger on both tables, which keeps the new columns equal to the per-type columns on every write | brief |
| `20261127090200_backfill_registry_refs` | fills the new columns. It refuses to run if a row sets two per-type columns. A row that sets none gets the reserved type `none` (6 tool refs on production, 17 Nov) | row locks for the length of one `UPDATE` per table |
| `20261127090300_constrain_registry_refs` | the `*_required` checks and three unique indexes, in one transaction | ACCESS EXCLUSIVE on both tables until it commits; the application is stopped |

At production size (1,751 tool refs, 1,157 project items) every statement takes well under a second.

## Before the deploy

- The production-copy rehearsal has passed (`run-rehearsal.sh 1`, kept by the Nova migration project, thread t-0047). It ran the earlier, non-transactional form of `20261127090300` (`NOT VALID` then `VALIDATE`, indexes built `CONCURRENTLY`); the transactional form was checked on a local test database only (see "Rollback").
- The release goes out at the merge moment agreed with Next.
- The application is stopped on both nodes before the migrations run, and no other writer uses the database until the deploy starts the new release. Melle accepts the brief downtime. `20261127090300` locks `tool_refs` and `project_items` until it commits, and nothing sets a `lock_timeout` for it.
- Just before the migrations, check read-only that no session is left on the tables. Expected: no rows.

  ```sql
  SELECT pid, state, wait_event_type, now() - xact_start AS xact_age, left(query, 80)
    FROM pg_stat_activity
   WHERE datname = current_database() AND pid <> pg_backend_pid()
     AND (xact_start < now() - interval '1 minute' OR query ~* 'tool_refs|project_items')
   ORDER BY xact_start;
  ```

## After the deploy

1. Run the verification query read-only on production: `core/docs/code-registry/registry-verify.sql`.
   - The four lines of the first query are `0`.
   - In the second query, `tool_type | none` is `6` (or whatever count the production shape query gave), and the other counts match.
2. To run the daily integrity check (`registry_integrity`, 03:30 UTC): add `registry_integrity` to `ENABLED_OBAN_PLUGINS` on each deployment.
   - The check only reports, as an error log when a reference doesn't hold. It never removes anything.
   - The same check by hand: `mix mica.registry.check`.

## If a registry migration fails

Each migration runs in one transaction, so a failed one leaves nothing behind and is not recorded; the migrations before it stay. Ecto stops at the first failure, so the migrations after it don't run either. A rerun runs the failed migration again from the start.

**What keeps running.** A failed migration stops the deploy before the restart. But the deploy links the new release as `current` on every node *before* it migrates (devops `master`, `roles/deployartifact/tasks/deploy.yml`), and `next.service` starts `current/bin/core`. Starting the service, or a reboot, before the recovery would run the new release on a database without its later migrations. This holds for a failed migration anywhere in the deploy, not only these.

- Check read-only on every node: `readlink /home/next/current`.
- To bring the application back before the cause is fixed, deploy the previous release again with `force`. Its migrate does nothing, because Ecto only runs migration files that aren't recorded yet. That is Next's and Melle's call.

**Locks.** If a migration seems stuck, look first, read-only: the activity query under "Before the deploy" and `pg_stat_activity`. Don't kill the ansible or ssh client: its database backend keeps waiting and holds its locks. Cancelling a backend (`pg_cancel_backend`) is a production action: Nova's call and Melle's go. A cancelled migration rolls back like a failed one.

**Find the cause** (read-only): a check fails on a row without a type (the first query of `registry-verify.sql`); a unique index fails on duplicates:

```sql
SELECT 'tool_refs', tool_type, tool_id::text, count(*) FROM tool_refs WHERE tool_id IS NOT NULL GROUP BY 2, 3 HAVING count(*) > 1
UNION ALL
SELECT 'project_items', item_type, item_id::text, count(*) FROM project_items WHERE item_id IS NOT NULL GROUP BY 2, 3 HAVING count(*) > 1
UNION ALL
SELECT 'storage per node', 'storage_endpoint', node_id::text, count(*) FROM project_items WHERE item_type = 'storage_endpoint' GROUP BY 3 HAVING count(*) > 1;
```

Resolving such rows is Nova's call; this note doesn't say how. Then deploy again (`force`).

## Rollback

Two steps; in most cases the first is enough.

1. **Revert the code.** Redeploy the previous release. No user-facing code reads the new columns, and the trigger keeps filling them underneath, so the old behaviour is back at once.
2. **If the database must go back too,** take the four migrations down one by one with `Ecto.Migrator.down/4`, in reverse order: the checks and indexes first, then the trigger, then the columns. These downs lock the tables too, so run the activity query under "Before the deploy" first.

   ```sh
   bin/core eval '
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
   - All four downs were rehearsed on a copy of production-shaped data: up, down, up. That rehearsal ran the earlier `:ok = …` form and the earlier, non-transactional `20261127090300`. The command above (with `already_down`) was checked with `mix run` on a local test database with all nine M39 migrations on 7 Dec: four `ok`, the five later versions kept, then a second run in a fresh VM gave four `already_down`. It has not run as `bin/core eval` in a release.
   - The transactional `20261127090300` was checked with `mix run` on a local test database with all M39 migrations on 7 Dec (Next t-0670). Its up gave the same two validated checks and three valid indexes as the earlier form (`pg_get_constraintdef`, `pg_get_indexdef`). Its down by version removed them and kept the five later versions. Through `Mica.Release.migrate()`, with duplicate tool refs the up failed on the first unique index, and with two storage items on one node on the last; both times neither check nor any index was left and the version was not recorded. With clean data it then migrated.
