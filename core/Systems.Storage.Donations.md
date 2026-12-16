# `Systems.Storage.Donations`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/storage/donations.ex#L1)

Reads the participant, key, session and tool from the name of a stored
donation (`Storage.Filename.generate/1`, e.g.
`assignment=5_task=9_participant=p1_source=cogflex_key=run1/summary.json`),
and groups donations per participant.

A name is `name=value` fields joined by `_`, the key last. The donate API
writes `task` before `participant`, the crew page `participant` before `task`.
New names hold `=` only in the key (`Storage.Filename.valid_identifier?/1`);
older names may hold it in a task or source, and names written before release
#29 keep empty fields (`source=`, `participant=`).

The participant is read only from a name with exactly one `participant=` (at
the start or after `_`) before its last `_key=`. Since release #32.1 the server
writes the participant of every crew member, before the key, so a task or
source that names another participant makes two there, and the name has none;
what the key holds after its last `_key=` can't. An older name with `=` in its
task or source and a single `participant=` keeps its participant. A name
cannot show the rest: before release #32.1 the participant came from the
client (the donate API's context, the crew page's panel info), so those names
carry the id the client reported, and a crew page name of then without a
participant could get one from its task.

The tool is the source, else the task, from a name that splits into fields:
every `_` followed by `name=` before the first `_key=` starts one, no field may
hold `=` or come twice, and an empty field counts as absent.

# `by_participant`

Files per participant, sorted on participant; files without one come last.

# `key`

# `participant`

# `session`

One run of a tool: the part of the key before the first `/` (`<run>/summary`),
or, in a key without `/`, before the first `-` (Feldspar's `<session>-<name>`).

# `summaries`

# `tool`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
