# `Systems.Assignment.PanelInfo`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/assignment/panel_info.ex#L1)

What the link a participant entered an assignment through tells about them there: the
panel (`:affiliate` or `:next`), the end-of-workflow URL (`redirect_url`) and the
participant id from the link.

The session keeps it per assignment, so another assignment opened in the same session
doesn't get it: not the end-of-workflow URL, so not the done button that needs it, and
not the participant id. The session is a cookie of at most 4 KB, so it keeps the info
of the five assignments entered last; an older one gets it again through its link.

# `get`

The info for the assignment with `assignment_id`, from a conn or a LiveView session;
`nil` when the session has none for it.

# `put`

Puts `info` in the session for the assignment with `assignment_id`, as the info of the
assignment entered last.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
