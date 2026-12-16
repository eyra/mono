# `Systems.NextAction.Controller`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/next_action/controller.ex#L1)

The button of a next action (`NextAction.Public.open_action/1`) leads here.
A click POSTs, with the page's CSRF token: the next action is cleared, then
the user goes where its button leads. A GET (the button opened in a new tab)
only goes there and clears nothing. Where that is comes from the stored next
action. Once it is gone, such as on a second click, the button's own path
(`to`) leads on when it is a path on this site; otherwise the To-do page.

# `auth_module`

# `open`

# `print_auth_roles`

# `show`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
