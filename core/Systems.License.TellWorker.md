# `Systems.License.TellWorker`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/license/tell_worker.ex#L1)

Tells a user how their license stands after support saved it
(`License.Public.tell_current/3`). `License.Public.save/4` inserts the job in
the same transaction as the change, so the tell is never lost after a save,
nor done for a save that was rolled back. Running it again tells nothing new.

# `new_tell`

The job that tells `user` about `license` after `by` saved it.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
