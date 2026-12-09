# `Mica.Registry.IntegrityWorker`
[🔗](https://github.com/eyra/mono/blob/main/mica/lib/mica/registry/integrity_worker.ex#L1)

Runs `Mica.Registry.Integrity.check/0` once a day (the `registry_integrity` cron
of `Systems.Workflow.System`). It logs the counts, as an error when a reference
doesn't hold, and never removes anything.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
