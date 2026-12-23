# `Systems.Monitor.Public`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/monitor/_public.ex#L1)

# `auth_module`

# `clear`

# `count`

# `event`

# `exists?`

# `latest_inserted_at`

When the newest event matching the template was logged (UTC), or nil.

# `log`

# `multi_log`

Adds the event to the Multi. Once it commits, the event is also emitted as the
telemetry event `[:monitor, :event, :count]` with the value as `count` and the
identifier's keys as metadata, without the keys that point at one person, such as
`user` and `account_features` (see `Mica.AppSignal.TelemetryHandler`).

# `multi_reset`

# `print_auth_roles`

# `reset`

# `sum`

# `unique`

# `unique_since`

The number of distinct events matching the template logged since `since` (UTC).

---

*Consult [api-reference.md](api-reference.md) for complete listing*
