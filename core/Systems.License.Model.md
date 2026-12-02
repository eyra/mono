# `Systems.License.Model`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/license/model.ex#L1)

A license support gave a user until an end date (`valid_until`, the last day
it counts), with who gave it and when, and once switched off, who switched it
off and when. The newest record of a user and license is that license's
state; giving it again adds a record, so earlier ones stay as its history.
`granted_by_system` marks a license given by no one (the transition, a seed):
without it, an empty `granted_by` means the giver deleted their account.

# `license`

```elixir
@type license() :: :publish | :pay_in
```

# `active?`

Whether the license counts on `today`: not switched off and not past its end date.

# `grant_changeset`

# `licenses`

# `revoke_changeset`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
