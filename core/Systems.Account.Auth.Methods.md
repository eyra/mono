# `Systems.Account.Auth.Methods`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/account/auth/methods.ex#L1)

The SaaS's sign-in methods, from `config :mica, :account, auth_methods:`, one entry per
method:

    centerdata: %{satellite: true, provider: %{expose_sub: true}},
    google: %{satellite: true, provider: %{mx_provider: "google"}},
    email: %{satellite: true}

- `satellite: true`: the method keeps a row per user (`satellite/1`); absent is false.
- `provider`: the method is an identity provider, with its settings; absent means it isn't
  one. Settings:
  - `mx_provider`: the mail provider whose addresses sign in with it
    (`provider_for_mx_provider/1`);
  - `expose_sub: true`: the sub of this method is exposed to researchers as the
    participant's id, in the participants download and data storage (`expose_sub_methods/0`).

# `expose_sub_methods`

The sign-in methods with `provider: %{expose_sub: true}`: the sub of such a method is
exposed to researchers as the participant's id (participants download and data storage).
The `sub` in its satellite is the one place Next keeps it.

# `methods`

The SaaS's sign-in methods and their settings; none when it configures none.

# `provider?`

# `provider_for_mx_provider`

# `provider_module`

The provider module of a sign-in method: `Systems.Account.Auth.Centerdata` for
`:centerdata`, or the SaaS's own, found the same way as its satellite.

# `providers`

# `satellite`

# `satellite_providers`

# `satellites`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
