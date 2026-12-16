# `Systems.Project.Assembly`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/project/_assembly.ex#L1)

# `append_path`

# `attach_storage_to_project`

# `auth_module`

# `create`

```elixir
@spec create(any(), any(), :empty) :: any()
```

# `create_item`

Creates a project item in `node`, from an assignment template or from a
prepared changeset. A template the user may not choose
(`Systems.Project.ItemTemplates.allowed?/2`) gives `{:error, :not_allowed}`.

# `delete`

# `print_auth_roles`

# `template`

# `update_auth`

# `update_path`

# `update_path`

```elixir
@spec update_path(
  Ecto.Multi.t(),
  %{
    :__struct__ =&gt; Systems.Project.ItemModel | Systems.Project.NodeModel,
    optional(atom()) =&gt; any()
  },
  any()
) :: any()
```

# `update_paths`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
