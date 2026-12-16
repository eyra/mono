# `Systems.Alliance.ResultController`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/alliance/result_controller.ex#L1)

Takes an Alliance's signed result (contract §4): `return/2` when the Alliance sends the
participant back with it, `create/2` when it posts it to the webhook. Both record it
with `Alliance.Public.record_result/2`, once per launch and status.

# `auth_module`

# `create`

The webhook: the body is the result token (`application/jwt`); 204 once recorded.

# `print_auth_roles`

# `return`

The return: records the result, then redirects to the assignment, so the token leaves
the address bar. A refused result redirects to this route without it and shows the
error there: the token names the member's `sub`, and shouldn't stay in the browser's
history either.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
