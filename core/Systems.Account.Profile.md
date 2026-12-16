# `Systems.Account.Profile`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/account/profile.ex#L1)

A profile the SaaS offers its users, such as a panel's: its name, as `Systems.Account.User`'s
`profiles` stores it (`Account.Public.add_profile/2`), and how the Admin page names it.
Systems offer profiles with `c:Mica.System.profiles/0`; what a profile does is the SaaS's.

# `label`

```elixir
@callback label() :: String.t()
```

How the Admin page names it.

# `name`

```elixir
@callback name() :: String.t()
```

The name stored on the user.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
