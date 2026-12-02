# `Systems.Account.PeopleEditorComponent`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/account/people_editor_component.ex#L1)

Reusable LiveComponent for managing a list of people (add/remove).

Features:
- Display list of current people with remove buttons
- Search by email to add new people
- Self-removal confirmation (when removing yourself)
- Sends `add_user` and `remove_user` events to parent

## Usage

    <.live_component
      module={Account.PeopleEditorComponent}
      id="people_editor"
      title="Members"
      people={@members}
      users={@available_users}
      current_user={@current_user}
    />

## Optional assigns
- `info` - a map of user id to a short text shown next to that person
- `keep_last` - when true (the default), the last person can't be removed
- `show_match_profile` - when false, a person found by email shows only that
  email, without name or photo, until they're added (default true)

## Events sent to parent
- `{:add_user, %{user: user}}` - when a user is added; the parent saves it
  and passes the new `people` and `users`
- `{:remove_user, %{user: user}}` - when a user is removed; the parent saves
  it and passes the new `people` and `users`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
