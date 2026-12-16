# `Frameworks.Audience`
[🔗](https://github.com/eyra/mono/blob/main/mica/frameworks/audience.ex#L1)

Who something is for: a list of conditions on the user, which all must hold.

Templates and project item types hold an Audience, for instance to say who may
choose them in a project's create dialog. The dialog and the server ask the
same question, `allows?/2`.

An Audience is declared in code, as a value returned by its holder, so nothing
is stored. A condition is `{selector, arg}`: the name of a
`Frameworks.Audience.Selector` and what it takes:

    Frameworks.Audience.everyone()
    Frameworks.Audience.new([{selector, arg}, ...])

Audience only knows the mechanism. Which selectors exist, and what a condition
means, belongs to the systems that offer them (`c:Mica.System.audience_selectors/0`).
A condition whose selector the SaaS doesn't offer lets no one in and is logged as
an error.

# `condition`

```elixir
@type condition() :: {atom(), term()}
```

# `t`

```elixir
@type t() :: %Frameworks.Audience{conditions: [condition()]}
```

# `allows?`

```elixir
@spec allows?(t(), struct() | nil) :: boolean()
```

Whether `user` meets every condition of `audience`. A visitor without an
account (`nil`) is in no Audience, also not in `everyone/0`'s.

# `everyone`

```elixir
@spec everyone() :: t()
```

The Audience without conditions: it lets everyone in.

# `new`

```elixir
@spec new([condition()]) :: t()
```

The Audience whose `conditions` (`{selector, arg}`) all must hold.

# `unknown_selectors`

```elixir
@spec unknown_selectors(t()) :: [atom()]
```

The selectors `audience` names that the SaaS doesn't offer.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
