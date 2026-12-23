# `Next.Frameworks.E2E.AccessFixtures`
[🔗](https://github.com/eyra/mono/blob/main/next/systems/e2e/access_fixtures.ex#L1)

The accounts and organisations of the E2E specs about who may do what:
licenses, research institutes and a pool's researcher list.

`setup/1` puts each of them back in the state a spec starts from, so a spec
that gave a license or added a member on an earlier run starts fresh. It
also takes away the projects the researchers made on earlier runs. Only
these E2E accounts and organisations change; the Panl pool only gains or
loses these E2E accounts on its researcher list.

The admin is an admin through the environment's admin list (`APP_ADMINS`,
`*@eyra.co` on dev); the other accounts are on example.org, so they are not.

# `setup`

Resets the fixtures and returns what the specs need of them. Where the admin
isn't on the admin list, or a reset fails, it returns no fixtures: the specs
that need them skip, and the other E2E specs still get theirs.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
