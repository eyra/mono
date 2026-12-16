# `Next.Systems.Profile.Kind`
[🔗](https://github.com/eyra/mono/blob/main/next/systems/profile/kind.ex#L1)

A profile of Next: a `Systems.Account.Profile` (its name and label) that also adds a
part to the app's Home (`Next.Systems.Profile.HomeBFFPage`). A user with several
profiles gets the part of each. `Next.Systems.Profile.Public.kinds/0` lists them.

# `part`

```elixir
@type part() :: %{link: struct() | nil, questionnaires: [struct()]}
```

# `home_part`

```elixir
@callback home_part(Systems.Account.User.t()) :: part()
```

Its part of Home: a link under the hero (a `Systems.BFF.Blocks.Section`, or nil), and
its questionnaires under "Contribute to research".

---

*Consult [api-reference.md](api-reference.md) for complete listing*
