# `Frameworks.Pixel.UserListItem`
[🔗](https://github.com/eyra/mono/blob/main/mica/frameworks/pixel/components/user_list_item.ex#L1)

A person's row in a `<table>`: photo, name, email, an optional `info` text,
action buttons and an optional confirmation row.

A function component, not a LiveComponent: a new LiveComponent row can take
its template from a row that is being removed at that moment (the search
result after Add), and LiveView 1.1's client then renders the new row empty
on its next update.

# `auth_module`

# `handle_info`

# `print_auth_roles`

# `row`

## Attributes

* `item` (`:map`) (required)

# `version`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
