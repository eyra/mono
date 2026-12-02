# `Systems.Notify.Controller`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/notify/controller.ex#L1)

The button of a next action that a notification shows
(`Notify.Public.open_action/2`) leads here. A click POSTs, with the page's
CSRF token: the notification is marked seen, which clears its next action,
then the user goes where the next action's button leads. A GET (the button
opened in a new tab) only goes there and marks nothing seen. Where that is
comes from the stored notification, never from the request.

# `auth_module`

# `open`

# `print_auth_roles`

# `show`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
