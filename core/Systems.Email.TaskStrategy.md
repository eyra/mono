# `Systems.Email.TaskStrategy`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/email/task_strategy.ex#L1)

Sends an email in the background, like `Bamboo.TaskSupervisorStrategy`.

An email that can't be sent writes one error line instead of crashing the
task:

  * a sign-in email (`:sign_in_mail` in its `private`, set by
    `Systems.Account.UserNotifier`):
    `Sign-in email delivery error: kind=<kind> reason=<reason>`, which an
    alert matches;
  * any other email:
    `Background email delivery error: template=<template> reason=<reason>`,
    where the template is the one `Bamboo.Phoenix` rendered, such as
    `contribution_declined`, or `unknown`.

The reason (`reason/1`) is the transport error, such as `:timeout`, or else
the error's module, never its message: the message of a `Bamboo.ApiError`
holds every parameter sent to the provider, the recipient and the body
included. A delivery that exits gives its reason only when it is an atom,
else `exit`.

# `reason`

Why a delivery failed, without the email: the transport error, such as
`:timeout`, else the error's module, such as `Bamboo.ApiError`, else
`unknown`.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
