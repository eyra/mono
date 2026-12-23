# `Systems.Crew.MemberModel`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/crew/member_model.ex#L1)

The schema for a participant.

A panel's CSV import (`Systems.Assignment.PanelImport`) keeps two fields here:
`label`, the operator's free-form handle for the participant, and `deactivated_at`, set
when an import deactivated (expired) them and cleared when they are made active again, by
an import or another way (`reset/2`). Only a participant an import deactivated is made
active again by a later import. `expired` keeps its own meaning.

# `reset`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
