# `Systems.Audience`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/audience/audience.ex#L1)

Who something is for: a list of conditions on the user, which all must hold.

Templates and project item types hold an Audience, for instance to say who may
choose them in a project's create dialog. The dialog and the server ask the
same question, `allows?/2`.

An Audience is declared in code, as a value returned by its holder, so nothing
is stored:

    Systems.Audience.everyone()
    Systems.Audience.pool_member(:citizens)

A condition is data:

  * `{:pool_member, slug}`: the user is on the researcher list of the pool
    whose name gives that slug in the organisation whose identifier is
    `[slug]` (`Systems.Pool.Public.get_by_org_slug/1`). A pool that isn't
    found lets no one in.

# `condition`

```elixir
@type condition() :: {:pool_member, atom()}
```

# `t`

```elixir
@type t() :: %Systems.Audience{conditions: [condition()]}
```

# `allows?`

```elixir
@spec allows?(t(), Systems.Account.User.t() | nil) :: boolean()
```

Whether `user` meets every condition of `audience`. A visitor without an
account (`nil`) is in no Audience, also not in `everyone/0`'s.

# `everyone`

```elixir
@spec everyone() :: t()
```

The Audience without conditions: it lets everyone in.

# `pool_member`

```elixir
@spec pool_member(atom()) :: t()
```

The Audience of the researchers on the list of the pool with `slug`.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
