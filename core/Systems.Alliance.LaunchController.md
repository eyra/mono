# `Systems.Alliance.LaunchController`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/alliance/launch_controller.ex#L1)

Starts a participant's task at its Alliance: signs a launch token at the moment of the
click and redirects the browser to the Alliance's launch URL with it (contract §3).

A session that the Alliance's own sign-in didn't start goes to that sign-in first and
comes back here. Like the crew page, it starts work only while the assignment is online
(or for a tester), with its consent signed and an activated account. A participant's
task whose questionnaire ID the operator hasn't filled in gets the "task not set up"
page, before any sign-in, so a participant and a tester in preview see that it isn't
configured. A task that already ended, or a user who isn't ready for work or isn't a
participant of the task's assignment, gets the "task unavailable" page: someone who
wasn't invited learns nothing about the task.

# `auth_module`

# `launch`

# `print_auth_roles`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
