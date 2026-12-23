# `Systems.Account.Auth`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/account/auth.ex#L1)

Orchestrates federated authentication against an external Identity
Provider (IdP).

An IdP — SURFconext, Google, … — proves the user owns an email address
and hands back a payload of proprietary fields ("userinfo"). Each IdP
is represented in code by a *provider module* that implements the
`Systems.Account.Auth.Provider` behaviour. A provider owns:

  * the satellite Ecto schema for that IdP (a row per linked identity)
  * the IdP-specific shape of `userinfo`

This module owns the flow that is identical across every IdP:

  1. Translate `userinfo` into a normalized Account.User attrs map via
     the provider's `user_attrs/1`.
  2. Locate (or create) the Eyra Account.User by `:email`.
  3. Attach a new satellite row if the user has none, or refresh the
     existing one.

Plugs/controllers call `authenticate/2` and react to the
`{:ok, %{user: ..., first_time?: ...}}` result.

# `result`

```elixir
@type result() :: %{user: Systems.Account.User.t(), first_time?: boolean()}
```

Result of a successful federated authentication.

# `user_attrs`

```elixir
@type user_attrs() :: %{:email =&gt; String.t(), optional(atom()) =&gt; any()}
```

Normalized Account.User attrs returned by `c:Provider.user_attrs/1`.

# `authenticate`

```elixir
@spec authenticate(
  provider :: module(),
  userinfo :: map(),
  register_overrides :: map()
) ::
  {:ok, result()} | {:error, Ecto.Changeset.t()}
```

Authenticate a federated sign-in.

On success returns `{:ok, %{user: user, first_time?: bool}}`. The
`first_time?` flag is `true` iff the Account.User was just created
during this call; callers use it to choose between the
post-registration landing (e.g. onboarding) and the regular
post-signin destination.

`register_overrides` is merged into the provider's `user_attrs/1`
output before registering a brand-new Account.User. Used for
situational data the IdP itself doesn't carry — for example, Google
sign-in passes `%{creator: creator?}` because the same Google
identity can be a researcher or a participant depending on which
signup flow they came from. Has no effect when the user already
exists.

# `authenticate_member`

```elixir
@spec authenticate_member(provider :: module(), userinfo :: map()) ::
  {:ok, result()} | {:error, Ecto.Changeset.t() | :invalid_sub | :address_taken}
```

Authenticates a sign-in through a panel, by the panel contract
(`core/docs/architecture/panels/contract.md`, §2): the member is found by the `sub` of the
panel's sign-in, never by email, since several members may share one address, such as a
family.

- A member the panel's `sub` already belongs to signs in to that account. Their address
  follows the panel's email: an account whose email is the panel's email or
  `<name>+<sub>@<domain>` from it keeps it, and any other moves to
  `<name>+<sub>@<domain>` of the panel's current email. Next gives such an account no
  other email: before it derived addresses, it took the panel's email as it was. So an
  account with neither is one whose panel email changed since Next set its address, also
  when the satellite already holds the new email. A panel's import may have enrolled them
  before they ever signed in (`enroll_member/2`): their first sign-in replaces the
  import's placeholder with `<name>+<sub>@<domain>`. Both are refused as below when
  another account holds that address.
- A new member gets an account of their own, with the address `<name>+<sub>@<domain>`:
  unique in Next and, at most providers, still delivered to the shared inbox.
- A `sub` with anything but letters, digits, `.`, `_` and `-`, or a `<name>+<sub>` longer
  than 64 characters, is refused (`{:error, :invalid_sub}`).
- When the `<name>+<sub>` address belongs to another account, the sign-in is refused
  (`{:error, :address_taken}`) and nothing is linked: anyone can sign up with that
  address, since its confirmation lands in the shared inbox.

The provider implements `get_user_by_sub/1`.

# `authenticate_or_transfer`

# `enroll_member`

```elixir
@spec enroll_member(method :: atom(), sub :: String.t()) ::
  {:ok, %{user: Systems.Account.User.t(), created?: boolean()}}
  | {:error, :invalid_sub | Ecto.Changeset.t()}
```

Enrolls a panel's member by the `sub` of the panel's sign-in (`method`, such as
`:centerdata`), before they ever sign in: a panel's CSV import
(`core/docs/architecture/panels/csv-import.md`).

Returns the user the `sub` belongs to as it is: an import never changes an existing user.
A `sub` Next hasn't seen gets a user of its own, without a password, with a random
placeholder address under the reserved `.invalid` domain until their first sign-in through
the panel (`authenticate_member/2`), which gives it their address and dispatches
`{:user, :created}`: before, there is no address to welcome them at. A `sub` that sign-in
would always refuse is refused here too (`{:error, :invalid_sub}`, `valid_member_sub?/1`).

# `enrolled_address?`

Whether `email` is the placeholder an import gave a member who hasn't signed in yet.

# `member_sub`

```elixir
@spec member_sub(integer()) :: String.t() | nil
```

The `sub` exposed to researchers as the user's participant id, from the satellite of a
sign-in method that exposes its `sub` (`Methods.expose_sub_methods/0`): the only place
Next keeps it. `nil` for a user without one, such as one whose satellite was removed.

# `member_subs`

```elixir
@spec member_subs() :: Ecto.Query.t()
```

Every user's exposed `sub` (`member_sub/1`), one row `%{user_id, sub}` per user to join on:
for a user with satellites of two such sign-ins, the one of the first in
`Methods.expose_sub_methods/0`. Empty when the SaaS has no such sign-in.

# `remove_auth_methods`

# `transfer`

# `valid_member_sub?`

Whether a panel's sign-in can ever accept `sub` (contract §2): only letters, digits, `.`,
`_` and `-`, and short enough for `<name>+<sub>` to fit in 64 characters with a
one-character name.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
