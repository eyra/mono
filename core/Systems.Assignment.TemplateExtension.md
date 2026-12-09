# `Systems.Assignment.TemplateExtension`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/assignment/template_extension.ex#L1)

An assignment template that a SaaS adds next to the built-in
`Systems.Assignment.Templates`.

A system offers its templates with `c:Mica.System.assignment_templates/0`:

    def assignment_templates, do: [MySaaS.Systems.Some.Template]

Each module defines the template struct (`defstruct [:id]`), implements
`Systems.Assignment.Template` for it and implements this behaviour.

# `default_language`
*optional* 

```elixir
@callback default_language() :: atom()
```

The language a new assignment from this template starts with. Without it the
assignment starts with `Systems.Assignment.Languages.default/0`.

# `enabled?`

```elixir
@callback enabled?() :: boolean()
```

Whether researchers can create new assignments from this template.

# `id`

```elixir
@callback id() :: atom()
```

The template id, stored as the assignment's `special`.

# `tool_description`

```elixir
@callback tool_description(special :: atom()) :: binary() | nil
```

Start screen description of a task with this workflow item special, or nil
to keep the tool's default.

# `all`

# `default_language`

# `enabled`

# `get`

# `template!`

# `title`

# `tool_description`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
