# `Mica.AppSignal.LiveView`
[🔗](https://github.com/eyra/mono/blob/main/mica/lib/mica/appsignal/live_view.ex#L1)

Attaches AppSignal's LiveView instrumentation (`Appsignal.Phoenix.LiveView`),
so a crash in mount, handle_params, handle_event or render, or in a live
component, is reported with the view it happened in.

AppSignal names a handle_event span after the event, `"View#handle_event
(event)"`, and tags it with it. The event name is whatever the client sends,
so anyone could create AppSignal actions, and error incidents, at will. Its two
handle_event start handlers are swapped for ones that leave the event out:
`"View#handle_event"`.

# `attach`

# `handle_event_start`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
