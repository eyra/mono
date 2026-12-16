# `Systems.NextAction.Public`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/next_action/_public.ex#L1)

The NextActions context.

# `auth_module`

# `clear_next_action`

Clears the next action of type `action` of the audience.

Options:
  * `:key` - the key it was created with
  * `:params` - only a next action whose params hold these values, or don't
    hold such a param at all (one stored before it was). Clears nothing that
    was created again for something else in the meantime.

# `clear_next_action_for_all`

Clears the next action of type `action` for every user who has it, as
`clear_next_action/3` does for one user. Takes the same options.

# `count_next_actions`

# `create_next_action`

Creates a next action for the audience.

Options:
  * `:key` - distinguishes several next actions of the same type for one user
  * `:params` - passed to the action's `to_view_model/2`
  * `:priority` - `:high`, `:normal` (default) or `:low`; lists show higher
    priorities first. Creating an existing next action again increases its
    count and only changes its priority when `:priority` is given. Leave the
    option out instead of passing `nil`, which the changeset refuses.

# `create_next_actions`

Creates the same next action for every user in `user_ids` with batched
inserts, for audiences too large for `create_next_action/3`. Takes the same
options. Users who already have it get its count increased, as with
`create_next_action/3`.

No `{:next_action, :created}` signal is sent: open pages and menu counters
show the new next actions on their next load. Returns the number of rows
inserted or updated.

# `list_next_actions`

# `list_next_actions_by_type`

Lists all next actions of a specific type for a user.

# `next_action_target`

Where the button of `user`'s next action of type `action` with `key` leads,
without clearing it: `{:ok, to}`, or `:error` when `user` has no such next
action. For a GET of `/todo/open`, such as the button opened in a new tab:
only a click (the POST) clears it.

# `next_best_action`

# `next_best_action!`

# `next_best_action_for_key`

Returns the next action for a specific key.

# `next_best_action_for_scope`

Returns the top next action for a user, scoped to a specific action module
and a set of key values (typically ids of the scoping object — assignments
in a project, pools in an org, etc.). Returns `nil` when nothing matches.

# `open_action`

The action of the button of a next action's view model (`to_view_model/1`)
on a web page: a click POSTs to `/todo/open`, which clears the next action
(`open_next_action/3`) and then leads where the button of its type leads
(`cta_action`). It carries that path too (`to`), so a second click, after
the first cleared the next action, still leads there. A button of its type
that already POSTs, such as a notification's (`Notify.Public.open_action/2`),
clears it itself and is returned as it is, as is the button of a map that
isn't a next action.

# `open_next_action`

Opens `user`'s next action of type `action` (its stored name) with `key`:
clears it and returns `{:ok, to}` with where its button leads. `:error` when
`user` has no such next action.

# `print_auth_roles`

# `to_view_model`

The view model of a stored next action, or `nil`. A next action whose type
this release doesn't have (stored by a later release, before a rollback or
during a rolling deploy) is `nil` too, so lists leave it out instead of
failing. It holds its type (`action_type`) and `key`, for `open_action/1`.

# `update_priority`

Gives every user's next action of type `action` with `:key` the
`:priority`, so lists order it anew. Returns how many changed.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
