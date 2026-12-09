# `Mica.Registry.Integrity`
[🔗](https://github.com/eyra/mono/blob/main/mica/lib/mica/registry/integrity.ex#L1)

Counts the tool refs and project items whose reference doesn't hold. Without one
foreign key per type (code-registry), this check is what finds them. It only
reports: it never removes anything, so a future archive feature can keep
references to archived targets (d-0030).

Per registered type it counts the rows whose target row is missing. Across all
types it counts the rows whose type the composition doesn't have, and the rows of
the reserved type `none` (expected: references kept from before 2023). Tool refs
that no workflow item holds are counted too; deleting a workflow item leaves them.

# `check`

The counts, per table.

# `problems?`

True when a reference doesn't hold: a missing target or an unknown type.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
