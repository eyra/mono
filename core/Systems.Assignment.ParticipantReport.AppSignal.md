# `Systems.Assignment.ParticipantReport.AppSignal`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/assignment/participant_report_app_signal.ex#L1)

Sends a participant report to AppSignal as an occurrence of one error incident: the
error `Systems.Assignment.ParticipantReport.Error` ("Participant report") with the
action "Participant report", in the namespace `participant_report`. A fixed error and
action make every report an occurrence of the same incident; the namespace lets a
notifier alert support on each one.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
