# code-registry, release 1: deploy notes and rollback

Release 1 of the code-registry data migration (`docs/nova-migration/plan.md`, step code-registry). No user-visible change: no user-facing code reads the new columns yet; only the integrity check (`Mica.Registry.Integrity`) does.

## What the release does

Four migrations run in `predeploy`, in this order:

| Migration | What | Lock |
|---|---|---|
| `20261127090000_add_registry_refs` | adds `tool_refs.tool_type`/`tool_id` and `project_items.item_type`/`item_id`, nullable | brief ACCESS EXCLUSIVE, catalogue only; `lock_timeout` 5 s |
| `20261127090100_sync_registry_refs` | the `registry_sync` trigger on both tables, which keeps the new columns equal to the per-type columns on every write | brief |
| `20261127090200_backfill_registry_refs` | fills the new columns. It refuses to run if a row sets two per-type columns. A row that sets none gets the reserved type `none` (6 tool refs on production, 17 Nov) | row locks for the length of one `UPDATE` per table |
| `20261127090300_constrain_registry_refs` | the `*_required` checks (`NOT VALID`, then `VALIDATE`) and three unique indexes, built `CONCURRENTLY` | writes continue |

At production size (1,751 tool refs, 1,157 project items) every statement takes well under a second.

## Before the deploy

- The production-copy rehearsal has passed (`run-rehearsal.sh 1`, kept by the Nova migration project, thread t-0047).
- The release goes out at the merge moment agreed with Next.

## After the deploy

1. Run the verification query read-only on production: `core/docs/code-registry/registry-verify.sql`.
   - The four lines of the first query are `0`.
   - In the second query, `tool_type | none` is `6` (or whatever count the production shape query gave), and the other counts match.
2. To run the daily integrity check (`registry_integrity`, 03:30 UTC): add `registry_integrity` to `ENABLED_OBAN_PLUGINS` on each deployment.
   - The check only reports, as an error log when a reference doesn't hold. It never removes anything.
   - The same check by hand: `mix mica.registry.check`.
3. Check that `20261127090300` left valid objects, read-only, in the same supervised session as step 1. It is not transactional, so a step that failed can leave a constraint or an INVALID index behind, and a rerun skips an INVALID index by name and still records the version (see "If `20261127090300` failed or is partial").

   ```sql
   BEGIN TRANSACTION READ ONLY;
   SELECT 'migration 20261127090300 recorded' AS check,
          count(*)::text AS value FROM schema_migrations WHERE version = 20261127090300
   UNION ALL
   SELECT 'constraint ' || conname, CASE WHEN convalidated THEN 'validated' ELSE 'NOT VALIDATED' END
     FROM pg_constraint WHERE conname IN ('tool_refs_tool_required', 'project_items_item_required')
   UNION ALL
   SELECT 'index ' || c.relname, CASE WHEN i.indisvalid AND i.indisready THEN 'valid' ELSE 'INVALID' END
     FROM pg_index i JOIN pg_class c ON c.oid = i.indexrelid
    WHERE c.relname IN ('tool_refs_tool_type_tool_id_index', 'project_items_item_type_item_id_index',
                        'project_items_storage_per_node_index')
   ORDER BY 1;
   ROLLBACK;
   ```

   Expected: six lines; `recorded` is `1`, both constraints `validated`, all three indexes `valid`. Anything else: stop, don't rerun the migration, and follow the next section.

## If `20261127090300` failed or is partial

The migration runs each step on its own (`@disable_ddl_transaction`), so a failure in the middle keeps the steps before it. Two states need a hand step before anything else; each is a schema change on production and needs Nova's call and Melle's go. The deploy itself stops at `predeploy` when a migration fails, so the previous release keeps running. A `NOT VALID` check or an INVALID index left behind doesn't stop it: the trigger fills the new columns for older code, and an INVALID index enforces nothing.

**Find the cause first** (read-only): a `VALIDATE` fails on a row without a type (the first query of `registry-verify.sql`); a unique index fails on duplicates:

```sql
SELECT 'tool_refs', tool_type, tool_id::text, count(*) FROM tool_refs WHERE tool_id IS NOT NULL GROUP BY 2, 3 HAVING count(*) > 1
UNION ALL
SELECT 'project_items', item_type, item_id::text, count(*) FROM project_items WHERE item_id IS NOT NULL GROUP BY 2, 3 HAVING count(*) > 1
UNION ALL
SELECT 'storage per node', 'storage_endpoint', node_id::text, count(*) FROM project_items WHERE item_type = 'storage_endpoint' GROUP BY 3 HAVING count(*) > 1;
```

Resolving such rows is Nova's call; this note doesn't say how.

**A. The version is not recorded** (the deploy failed in `20261127090300`). A rerun as it is stops on `constraint … already exists`. Remove what the failed run left, then deploy again (`force`):

```sql
DROP INDEX CONCURRENTLY IF EXISTS project_items_storage_per_node_index;
DROP INDEX CONCURRENTLY IF EXISTS project_items_item_type_item_id_index;
DROP INDEX CONCURRENTLY IF EXISTS tool_refs_tool_type_tool_id_index;
ALTER TABLE project_items DROP CONSTRAINT IF EXISTS project_items_item_required;
ALTER TABLE tool_refs DROP CONSTRAINT IF EXISTS tool_refs_tool_required;
```

Run these one by one (not in a transaction: `DROP INDEX CONCURRENTLY` refuses one). They are the migration's own `down`, which `Ecto.Migrator.down/4` skips here because the version isn't recorded.

**B. The version is recorded, but a constraint is `NOT VALIDATED` or an index `INVALID`.** Take `20261127090300` alone down by version, then migrate up, which runs only it again:

```sh
bin/core eval '
Application.load(:mica)
dir = Application.app_dir(:mica, "priv/repo/migrations")

Ecto.Migrator.with_repo(Mica.Repo, fn repo ->
  [{module, _}] = Code.require_file("20261127090300_constrain_registry_refs.exs", dir)
  result = Ecto.Migrator.down(repo, 20261127090300, module)
  true = result in [:ok, :already_down]
  IO.puts("20261127090300_constrain_registry_refs: #{result}")
end)'
bin/core eval 'Mica.Release.migrate()'
```

After A or B, run the check of "After the deploy" step 3 again.

How far this is tested: on a local test database (7 Dec, Next t-0645), both states were made by hand (A: the first check added `NOT VALID` and an index marked INVALID, version not recorded; B: version recorded, one index marked INVALID through `pg_index`). The check above showed them. For A, the rerun failed on the existing constraint, and after the cleanup statements it ran and the check showed six good lines. For B, a migrate was a no-op, and down by version then up gave six good lines with the five later migrations kept. The loops ran with `mix run`, not as `bin/core eval` in a release, and nothing was tried on production or its copy.

## Rollback

Two steps; in most cases the first is enough.

1. **Revert the code.** Redeploy the previous release. No user-facing code reads the new columns, and the trigger keeps filling them underneath, so the old behaviour is back at once.
2. **If the database must go back too,** take the four migrations down one by one with `Ecto.Migrator.down/4`, in reverse order: the checks and indexes first, then the trigger, then the columns.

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
   - All four downs were rehearsed on a copy of production-shaped data: up, down, up. That rehearsal ran the earlier `:ok = …` form. The command above (with `already_down`) was checked with `mix run` on a local test database with all nine M39 migrations on 7 Dec: four `ok`, the five later versions kept, then a second run in a fresh VM gave four `already_down`. It has not run as `bin/core eval` in a release.
