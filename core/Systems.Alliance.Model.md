# `Systems.Alliance.Model`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/alliance/model.ex#L1)

An organisation's external platform that is also its members' sign-in: Next sends a
participant there with a launch token it signed and gets a result back that the platform
signed (`core/docs/architecture/panels/contract.md`, a "survey host").

- `identity_provider`: the sign-in method (`Systems.Account.Auth.Methods`) whose `sub` the
  platform knows its members by; Next launches only participants who signed in with it.
  It must be a configured provider with a satellite (a `sub` of its own); that it is the
  platform's own sign-in is up to whoever registers the Alliance.
- `launch_url`: where Next sends a participant, one for all of the platform's questionnaires.
- `audience`: the `aud` of a launch token, chosen by the platform.
- `issuer`: the `iss` of the platform's result tokens.
- `result_jwks_url` or `result_jwks`: the public keys that verify its results, published by
  the platform or given at its registration.

A plain Alliance tool (a questionnaire link, such as Qualtrics) has no Alliance.

# `t`

```elixir
@type t() :: %Systems.Alliance.Model{
  __meta__: term(),
  audience: term(),
  id: term(),
  identity_provider: term(),
  inserted_at: term(),
  issuer: term(),
  launch_url: term(),
  name: term(),
  org: term(),
  org_id: term(),
  result_jwks: term(),
  result_jwks_url: term(),
  updated_at: term()
}
```

# `allowed_url?`

Whether `url` may be one of an Alliance's URLs: https, and http only where allowed.

# `changeset`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
