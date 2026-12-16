# `Systems.Pool.MemberSelector`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/pool/member_selector.ex#L1)

The Audience condition `{:pool_member, slug}`: the user is on the researcher list of
the pool whose name gives that slug in the organisation whose identifier is `[slug]`
(`Systems.Pool.Public.get_by_org_slug/1`). A pool that isn't found lets no one in, and
neither does an archived pool or a pool in an archived organisation.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
