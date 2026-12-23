# `Systems.Assignment.ParticipantReport`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/assignment/participant_report.ex#L1)

A participant's report of a technical problem with one of their tasks, such as an app
that stopped before they finished. Support gets it in AppSignal: every report is one
occurrence of the error "Participant report" in the namespace `participant_report`, so
all reports add up in one incident.

A report holds only Next's own ids, taken from the server, never from the browser: no
affiliate identifier, panel sub, email address, name, request parameters or session.
AppSignal adds the app's revision and the time.

A participant sends at most 3 reports per crew task per clock hour; above that,
`report/2` sends nothing.

# `context`

```elixir
@type context() :: %{
  assignment_id: integer(),
  workflow_item_id: integer(),
  crew_task_id: integer(),
  user_id: integer()
}
```

# `send_report`

```elixir
@callback send_report(tags :: %{required(atom()) =&gt; String.t() | integer() | boolean()}) ::
  any()
```

Sends one report with its tags to the place support reads it.

# `context`

The context of a report about the participant's crew task. The crew member and whether
the participant is a tester are looked up when a report is sent.

# `report`

```elixir
@spec report(context(), map()) :: :sent | :rate_limited
```

Sends the report, with `host_tags` from the view that shows Report: only `tool_id` and
`platform` are kept, so a host can't replace an id or add another value. Returns
`:rate_limited` without sending when the participant already sent 3 reports
about this crew task in this clock hour (a fixed window, so up to 6 can
arrive around the turn of an hour).

---

*Consult [api-reference.md](api-reference.md) for complete listing*
