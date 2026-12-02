# `Systems.License.ReminderWorker`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/license/reminder_worker.ex#L1)

Scheduled Oban worker that reminds users whose license ends within 14 days
(`License.Public.remind/1`) and tells users whose license has passed its end
date (`License.Public.tell_ended/1`). Runs daily (`License.System.oban_crons/0`).

---

*Consult [api-reference.md](api-reference.md) for complete listing*
