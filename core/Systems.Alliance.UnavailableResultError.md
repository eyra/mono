# `Systems.Alliance.UnavailableResultError`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/alliance/unavailable_result_error.ex#L1)

The error Next reports to AppSignal when a survey host ends a task with `unavailable`
(`Systems.Alliance.Public.record_result/2`), so an alert goes out. Next accepts the
result and the task counts as finished, but no host is expected to send one.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
