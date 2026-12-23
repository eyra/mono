# `Systems.Alliance.ResultToken`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/alliance/result_token.ex#L1)

Checks a result token an Alliance sent back (contract §4.1), in the contract's order:

1. the header: `ES256` or `RS256`, `typ` `questionnaire-result+jwt`, a `kid`; keys are
   never taken from the token (`jku`, `x5u`, `jwk` and `x5c` are ignored);
2. the signature, against the result keys of the Alliance whose issuer is `iss`;
3. `aud` is Next's issuer and `exp` hasn't passed (30 seconds of clock skew);
4. `launch` is a launch Next issued to this Alliance for this questionnaire, and `sub` is
   the one the Alliance's sign-in gives the launch's user (`Alliance.Public.sub/2`): Next
   doesn't keep it with the launch;
5. `status` is one the contract knows.

Whether the result is new (`jti`, launch and status) is up to `Alliance.Public`.

# `result`

```elixir
@type result() :: %{
  alliance: Systems.Alliance.Model.t(),
  launch: Systems.Alliance.LaunchModel.t(),
  status: atom(),
  reason: String.t() | nil,
  jti: String.t(),
  expires_at: DateTime.t()
}
```

# `skew_seconds`

# `verify`

```elixir
@spec verify(String.t(), String.t()) :: {:ok, result()} | {:error, atom()}
```

---

*Consult [api-reference.md](api-reference.md) for complete listing*
