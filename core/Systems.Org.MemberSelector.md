# `Systems.Org.MemberSelector`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/org/member_selector.ex#L1)

The Audience condition `{:org_member, slug}`: the user is a member of the organisation
whose identifier is `[slug]`; being its owner isn't enough. An organisation that isn't
found, or is archived, lets no one in. The identifier is unique and only system admins
change it, so no one else can make their organisation match, also not by its name.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
