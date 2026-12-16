# `Systems.Alliance.ResultModel`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/alliance/result_model.ex#L1)

A result an Alliance reported for a launch: `completed`, `incomplete` or `unavailable`,
with the platform's own `reason`. One per launch and status, so a result that arrives by
return and by webhook is kept once; `jti` is the result token's, kept against replay and
unique per Alliance.

# `changeset`

# `statuses`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
