# `Systems.Account.PeopleHelpers`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/account/people_helpers.ex#L1)

Shared helpers for building people/user display items with confirmation rows.

# `build_confirm_row`

Builds a confirmation row map for removal UI. Without `text`, it asks to
confirm removing yourself.

Returns a map with:
- confirm_row_visible?: true
- confirm_row_text: localized confirmation text
- confirm_row_action_buttons: confirm and cancel buttons

---

*Consult [api-reference.md](api-reference.md) for complete listing*
