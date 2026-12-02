# `Systems.Org.MembershipModel`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/org/membership_model.ex#L1)

Records who added a member to an organisation and when, and once the member is
removed, who removed them and when. The `:member` role on the organisation's
auth node is the membership itself; this record is its history. A member added
again gets a new record.

# `add_changeset`

# `remove_changeset`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
