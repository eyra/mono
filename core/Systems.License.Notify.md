# `Systems.License.Notify`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/license/_notify.ex#L1)

The notifications about a user's license (`License.Public.tell_current/3`), each
shown as a next action on the Actions channel (`:na`).

# `notify_events`

Returns the list of `{event_type, opts}` declared in this module. Used
by `Systems.Notify.EventType` to build the global registry.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
