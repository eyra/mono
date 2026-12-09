# `MicaWeb.Platform`
[🔗](https://github.com/eyra/mono/blob/main/mica/lib/mica_web/platform.ex#L1)

The operating system class of a user agent, for logs: `:ios`, `:android`, `:desktop` or
`:unknown`. The user agent itself is neither stored nor logged. A root LiveView that mounts
`MicaWeb.Live.Hook.Platform` gets it as `@platform`.

An iPad that asks for desktop sites sends a Mac user agent, so it counts as desktop.

# `t`

```elixir
@type t() :: :ios | :android | :desktop | :unknown
```

# `classify`

```elixir
@spec classify(String.t() | nil) :: t()
```

---

*Consult [api-reference.md](api-reference.md) for complete listing*
