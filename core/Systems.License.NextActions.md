# `Systems.License.NextActions`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/license/next_actions.ex#L1)

The To-dos that show the notifications about a user's license
(`License.Notify`): `Given` when support gives it or gives it again,
`SwitchedOff` when support switches it off, `Reminder` from 14 days before
its end date, and `Ended` once its end date has passed. Their params are the
notification's metadata (`"license"`, `"valid_until"`). A user has at most
one of them per license: each new one marks the earlier ones seen
(`License.Public.tell_current/3`). Clicking the button opens the notification, which
marks it seen and clears the To-do (`Notify.Public.open_action/2`).

# `format_date`

An end date in a To-do's params, written as `License.Public.format_date/1` does.

# `license`

The license of a To-do's params.

# `name`

The name of `license` in a To-do.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
