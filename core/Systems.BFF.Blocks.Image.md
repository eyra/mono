# `Systems.BFF.Blocks.Image`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/bff/blocks.ex#L0)

Block `image`.

# `t`

```elixir
@type t() :: %Systems.BFF.Blocks.Image{
  alt: String.t() | nil,
  id: String.t(),
  image_url: String.t(),
  placement: (:inline | :hero) | nil
}
```

# `to_map`

```elixir
@spec to_map(t()) :: map()
```

The wire shape, ready for any JSON encoder.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
