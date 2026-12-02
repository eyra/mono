# `Systems.Notify.Public`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/notify/_public.ex#L1)

Public API for `Systems.Notify`. Domain code calls `record_event/1` from
wherever a notifiable thing happens; the scheduler + channels take it from
there.

# `list_recorded`

The events of `type` with `correlation_id` recorded so far, of all users or
of the user with `subject_user_id`: `%{subject_user_id: id, metadata: map}`
each, also those already seen.

# `mark_seen`

Mark messages as seen by the user. Each channel adapter's `mark_seen/1`
callback (if implemented) runs the side effect (e.g. NA clears the NBA);
message status flips to `:seen` and `seen_at` stamped.

Filter options (at least one required):

    * `correlation_id: "participation:42"` — match a specific correlation
    * `event_types: [:contribution_accepted, :contribution_declined]` — match by type

Idempotent: messages already `:seen` are ignored. A message whose channel the
composition doesn't have is marked `:failed` instead and not counted.

# `message_target`

Where the button of `user`'s notification message `message_id` on the `:na`
channel leads, without marking it seen: `{:ok, to}`, or `:error` when `user`
has no such message. For a GET of `/notify/open/:id`, such as the button
opened in a new tab: only a click (the POST) marks it seen.

# `open_action`

The button of a next action that a notification on the `:na` (Actions)
channel shows: it opens the notification (`open_message/2`), which marks it
seen and then leads to `to`. Without a notification in `params` (the next
action wasn't delivered through Notify), it leads to `to` directly.

Opening changes state, so it is a POST with the page's CSRF token
(`POST /notify/open/:id`): another site can't open a user's notifications.
The action also says where it leads (`destination`), for a client that
can't send that POST, such as the app's Home (`Home.BFFPage`).

# `open_message`

Opens `user`'s notification message `message_id` on the `:na` channel: marks
it seen, which clears its next action (`mark_seen/2`), and returns
`{:ok, to}` with where the next action's button leads. `:error` when `user`
has no such message.

# `record_event`

Record a domain event and hand it to the scheduler.

Also increments a `Systems.Monitor` counter for aggregate observability;
Monitor failures don't fail the event persistence.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
