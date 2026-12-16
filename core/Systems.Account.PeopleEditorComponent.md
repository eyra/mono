# `Systems.Account.PeopleEditorComponent`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/account/people_editor_component.ex#L1)

Reusable LiveComponent for managing a list of people (add/remove).

Features:
- Display list of current people with remove buttons
- Search by email to add new people
- Removal confirmation (when removing yourself, or for everyone with
  `confirm_remove_text`)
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
- `title` - the heading above the people, with their count; without it
  there is no heading
- `info` - a map of user id to a short text shown next to that person
- `keep_last` - when true (the default), the last person can't be removed
- `show_match_profile` - when false, a person found by email shows only that
  email, without name or photo, until they're added (default true)
- `find_user` - a function that takes the full email address typed in the
  search and returns the account with that address, `nil` when there is
  none, or `{:error, message}` when that account can't be added; the
  message shows in the place of the account. Use it to look the address
  up on the server instead of passing every account as `users`. By
  default the address is matched against `users`.
- `confirm_remove_text` - when given, every removal asks to confirm with
  this text; by default only removing yourself asks
- `confirm_self_removal` - when false, removing yourself doesn't ask for
  confirmation either (default true)
- `empty_text` - a text shown below the title while the list is empty

## Events sent to parent
- `{:add_user, %{user: user}}` - when a user is added; the parent saves it
  and passes the new `people` and `users`
- `{:remove_user, %{user: user}}` - when a user is removed; the parent saves
  it and passes the new `people` and `users`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
