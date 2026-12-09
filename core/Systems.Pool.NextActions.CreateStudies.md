# `Systems.Pool.NextActions.CreateStudies`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/pool/next_actions/create_studies.ex#L1)

The To-do that tells a researcher they are on a pool's researcher list and can
now create studies in that pool. Created when the pool manager adds them
(`Pool.Public.add_researcher/3`), cleared when they are removed
(`Pool.Public.remove_researcher/3`), keyed by the pool's id.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
