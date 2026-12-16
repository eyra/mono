# `Systems.Alliance.KeySet`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/alliance/key_set.ex#L1)

The public keys that verify an Alliance's result tokens: the JWK Set stored for it at registration,
or the one it publishes at `result_jwks_url`.

A published set is fetched once and kept for 5 minutes. A key in it is used at once,
also once the set is older: that only starts a refresh in the background, so a result
never waits for a fetch of a set that has its key. An unknown `kid` fetches the set again
and waits for that fetch, so a rotated key works at once. Fetches are limited to one at a
time and at most one a minute per Alliance on each node, however many tokens arrive at
once (`KeySet.Fetcher`); everyone waiting for a fetch gets its outcome as soon as it
ends.

A failed fetch keeps the last good keys, for a grace of 10 minutes past the 5: a set
last fetched more than 15 minutes ago is no longer used, however the fetches fail. So a
key the Alliance removed from its set stops working within 15 minutes, also while Next
can't reach the set; until a fetch succeeds again, results wait (the Alliance's webhook
retries them).

A fetch follows up to 3 redirects, each to a URL an Alliance may have (https outside
development and tests) on the same host as the registered URL (in any letter case), and
gives up after 10 seconds in all, however slowly a server sends. A redirect to another
host is logged and not followed.

# `key`

```elixir
@spec key(Systems.Alliance.Model.t() | map(), String.t()) :: {:ok, map()} | :error
```

The JWK with `kid` for `alliance`, or `:error`.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
