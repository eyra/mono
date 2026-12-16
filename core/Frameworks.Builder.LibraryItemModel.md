# `Frameworks.Builder.LibraryItemModel`
[🔗](https://github.com/eyra/mono/blob/main/mica/frameworks/builder/library_item_model.ex#L1)

An item a builder can add. `required?` is copied onto what is added: only required
items count when deciding whether a participant finished their tasks.

`special` is the kind stored on what is added; it is `id` unless several items of one
kind are offered, such as a questionnaire block per Alliance. `tool_attrs` are given to
the tool the item creates, such as the Alliance a questionnaire launches at.

# `t`

```elixir
@type t() :: %Frameworks.Builder.LibraryItemModel{
  description: binary() | nil,
  id: atom() | binary(),
  required?: boolean(),
  special: atom() | nil,
  tags: [binary()] | nil,
  title: binary(),
  tool_attrs: map(),
  type: atom() | tuple()
}
```

# `special`

The kind stored on what `item` adds.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
