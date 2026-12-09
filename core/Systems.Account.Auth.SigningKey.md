# `Systems.Account.Auth.SigningKey`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/account/auth/signing_key.ex#L1)

The host's signing keys: it signs tokens it hands to other parties about a user (such as
a questionnaire launch for a survey host) and publishes the public keys at
`/.well-known/jwks.json`, so they can check them.

Keys are configured as PEM-encoded EC P-256 private keys (`ES256`), current first:

    config :mica, Systems.Account.Auth.SigningKey, keys: [current_pem, previous_pem]

The host signs with the current key and publishes all of them, so a token signed just
before a rotation still checks out. Without keys the key set is empty and `sign/1`
returns `{:error, :no_signing_key}`. Development and tests configure `keys: :generated`:
one random key, made on first use and kept until the app stops.

A key's ID is the RFC 7638 thumbprint of its public JWK, so it follows from the key and
needs no configuration. The private key never leaves the struct: `inspect/2` hides it.

# `t`

```elixir
@type t() :: %Systems.Account.Auth.SigningKey{
  kid: String.t(),
  private_key_pem: String.t(),
  public_jwk: map()
}
```

# `from_pem!`

```elixir
@spec from_pem!(String.t()) :: t()
```

Like `parse_pem/1`, but raises for anything but an EC P-256 private key.

# `generate`

```elixir
@spec generate() :: t()
```

A new random key, for development and tests.

# `key_set`

```elixir
@spec key_set() :: %{required(String.t()) =&gt; [map()]}
```

The public keys as a JWK Set (RFC 7517).

# `keys`

```elixir
@spec keys() :: [t()]
```

The configured keys, current first.

# `parse_pem`

```elixir
@spec parse_pem(String.t()) :: t() | :error
```

A key from one PEM-encoded EC P-256 private key (SEC 1 `EC PRIVATE KEY` or PKCS #8
`PRIVATE KEY`), or `:error` for anything else.

# `sign`

```elixir
@spec sign(map(), keyword()) :: {:ok, String.t()} | {:error, term()}
```

A JWT with `claims`, signed with the current key. Its header names the key's `kid` and
the token's type: `typ` (default `"JWT"`), so a party can tell one kind of token from
another (RFC 8725, explicit typing).

---

*Consult [api-reference.md](api-reference.md) for complete listing*
