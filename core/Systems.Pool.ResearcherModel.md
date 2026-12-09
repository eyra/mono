# `Systems.Pool.ResearcherModel`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/pool/researcher_model.ex#L1)

Records who invited a researcher to a pool's researcher list and when, and
once the researcher is removed, who removed them and when. The `:beneficiary`
role on the pool's auth node is the place on the list itself; this record is
its history. A researcher invited again gets a new record.

# `invite_changeset`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
