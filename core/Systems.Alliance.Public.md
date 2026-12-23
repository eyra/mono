# `Systems.Alliance.Public`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/alliance/_public.ex#L1)

Alliance tools allow a researcher to setup a link to an external web
tool. The participant goes through the flow described below:

- Receive invitation to start a alliance (mail, push etc.).
- Open alliance tool, this opens it on the platform and requires authentication.
- The participant is then redirected to the alliance at a 3rd party web-application.
- After completion the user is redirect back to the platform.
- The platform registers the completion of this alliance for the participant.

A researcher is required to configure the 3rd party application with a redirect
link. The redirect link to be used is show on the alliance tool configuration
screen (with copy button).

IDEA: The tool requires a sucessful round-trip with a verify flow to ensure
that everything is configured correctly.

Participants need to be invited to a particular alliance explicitly. This avoids
the situation where a new user joins a study and then can immediately complete
previous alliances.

Once a participant has completed a alliance they are no longer allowed to enter it
a second time. The status is clearly shown when the attempt to do so.

IDEA: A list of alliances can be access by the notification icon which is shown
on all screens.

# `auth_module`

# `change_tool`

Returns an `%Ecto.Changeset{}` for tracking alliance_tool changes.

# `copy`

# `get_tool`

# `get_tool!`

Gets a single alliance_tool.

Raises `Ecto.NoResultsError` if the Alliance tool does not exist.

# `launch`

The URL that starts `task` at the tool's Alliance for `user`: the Alliance's launch URL
with a launch token Next signed (contract §3.2). `context` carries Next's `issuer` and
the `return_url` the Alliance sends the participant back to.

Refuses a task whose questionnaire ID the operator hasn't filled in
(`{:error, :not_configured}`), a task that already ended, and a user who didn't sign in
with the Alliance's own sign-in, since the token's `sub` is the one that sign-in issued.

# `library_item`

A template's survey-host block (`resolve_library_items/2`): the questionnaire block of
the Alliance with `key`. The template gives its title and text; the Alliance's name is
internal and never shown in the Library or the task form (Melle, 23 Dec 2026).

# `list_tools`

Returns the list of alliance_tools.

# `prepare_tool`

Creates a alliance_tool.

# `print_auth_roles`

# `ready?`

# `record_result`

Records a result token an Alliance sent, by return or by webhook, and applies it to the
task (contract §4.5): `completed` and `unavailable` are final and the first one ends the
task; `incomplete` leaves it open. A result Next already has for that launch and status
is acknowledged as it is; a `jti` the Alliance used before is refused.

An `unavailable` result that ends the task is reported to AppSignal as an error
(`Alliance.UnavailableResultError`), with Next's own ids only: the Alliance's, the
assignment's and the crew task's.

# `resolve_library_items`

`workflow_config` with each of its survey-host blocks (`library_item/3`) tied to the
Alliance with that block's key, among the Alliances of the organisations `user` is a
member of. A block whose Alliance isn't there, and every such block on a page without a
signed-in user, is left out. Members only, as for the panel import
(`Systems.Assignment.PanelImport.may_import?/3`): an owner who isn't a member couldn't
enroll anyone on such a task.

The block sets the task's Alliance, which nothing else can change: the task launches
only at that Alliance's registered launch URL, and its operator fills in only the
questionnaire ID.

# `signed_result_required?`

Whether `task` is a task at an Alliance: one that only a result the Alliance signed may
complete (`Crew.Public.complete_task/1` asks).

# `sub`

The `sub` the Alliance's own sign-in gives the user, from its satellite: the only place
Next keeps it. A launch token names it, and a result must name it again
(`Alliance.ResultToken`). `{:error, :not_signed_in_with_identity_provider}` for a user
without one, such as one whose satellite was deleted with their account.

# `update_tool`

# `update_tool`

Updates a alliance_tool.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
