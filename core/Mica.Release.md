# `Mica.Release`
[🔗](https://github.com/eyra/mono/blob/main/mica/lib/mica/release.ex#L1)

# `migrate`

Runs the migrations of Mica and the SaaS's systems (`Mica.SaaS.migrations_paths/0`).

# `rollback`

# `seed`

Runs idempotent seeds for the current deploy environment.
Should be invoked from the release startup script after `migrate/0`.

# `seed_test_user`

Seeds a test creator account for Playwright tests, with a Publish license.
An existing test creator whose Publish license has ended gets a new one.
Only use on dev/test environments, never on production.

# `test_user_email`

The email address of the test creator `seed_test_user/0` seeds.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
