# `Next.Systems.Announcement.Public`
[🔗](https://github.com/eyra/mono/blob/main/next/systems/announcement/_public.ex#L1)

Create, change and read announcements and their recipients.

A recipient row (`Next.Systems.Announcement.RecipientModel`) records that one user
received an announcement and when they read it. Only users with a recipient
row may open a published announcement (`get_received/2`).

# `audience_filters`

The filters that narrow the group audience of an announcement: one per
license (`Systems.License.Public.licenses/0`, so Pay-in only behind its
flag). The group is always creators; these come on top, combined with AND.

# `copy_announcement`

Creates a draft by `author` with the kind, title, summary, body and priority
of `original` (`Next.Systems.Announcement.Model.copy/1`), for an audience
chosen anew. The original stays as it is.

# `count_audiences`

The number of recipients each published announcement was published to, as
a map from announcement id to count. Unpublished announcements count 0.

# `create_announcement`

Creates an announcement by `author`: a draft, with the fields in `attrs` and
the defaults for the rest (no text yet, normal priority, all creators).

# `deliver_announcement`

Gives every recipient of a published announcement a recipient row and a
To-do, with one insert for the rows and batched inserts for the To-dos.
Recipients who already have a row are skipped, so running it again adds
nothing. Users deleted since publication are left out. Returns
`{:ok, count}` with the number of recipients added.

The announcement is read with a share lock in the same transaction, so a
priority change (`update_announcement/2`) waits for the To-dos and then
moves them, or comes first and they get the new priority.

# `get_announcement`

# `get_announcement!`

# `get_audience_person_by_email`

The confirmed creator whose email is exactly `email`, with their profile
preloaded, or `nil`: who an admin can add to the people an announcement
goes to (`Systems.Account.PeopleEditorComponent`'s `find_user`).

# `get_received`

The recipient row of `user` for the announcement with `announcement_id`, with
the announcement preloaded, or `nil` when the user did not receive it or it
is not published.

# `list_announcements`

All announcements, newest first.

# `list_audience_ids`

The ids of the users the audience of `announcement` reaches today, always
creators with a confirmed account:

- `:group`: every creator that has every license in `audience_filters`.
  Filters other than `audience_filters/0` are ignored.
- `:people`: the users in `audience_user_ids`, in that order, without the
  ones who are no longer a confirmed creator or whose account is gone.

# `list_audience_people`

The users of `user_ids` an announcement can be sent to (confirmed
creators), in the order of `user_ids`, with their profile preloaded.

# `list_received`

The published announcements `user` received, as recipient rows with the announcement
preloaded, newest publication first. `limit: n` returns only the `n` newest.

# `list_recipients`

The recipient rows of `announcement`.

# `mark_read`

Marks the announcement read for the recipient and clears its To-do.
`read_at` is set only once and keeps the time of the first opening. The
To-do is cleared on every call, so one that is left or comes back after
the first opening goes too. Returns the recipient with `read_at` set.

# `publish_announcement`

Publishes an unpublished announcement to its audience
(`list_audience_ids/1`), as last saved. The audience is resolved here,
once, and stored on the announcement; a job then gives every recipient a
recipient row and a To-do (`deliver_announcement/1`). Publishing sends no
email (`send_email/1`).

`announcement` is the copy the page saved last. The row is locked and
checked in the same transaction as the publication: returns
`{:error, :changed_since_loaded}` when it was saved since that copy, so
what is published is what the page shows.

Returns `{:error, changeset}` with an error on each field Publish needs and
doesn't have (`Next.Systems.Announcement.Model.publish_changeset/2`): an
empty title, summary or body, or nobody in the audience. Returns
`{:error, :already_published}` when it was published before.

# `send_email`

Emails a published announcement, with its current title and body
(`Next.Systems.Announcement.EmailTemplate`), to its recipients whose
account still exists, in batches, and records when and to how many on the
announcement (`last_emailed_at`, `last_emailed_count`). It can be sent
again, such as after a big change; each time emails everyone once.
Returns the announcement with the new record, or
`{:error, :not_published}` for a draft.

# `update_announcement`

Changes an announcement and dispatches `{:announcement, :updated}`, so the
pages that show it refresh. A published announcement's changes show to its
recipients at once: nothing is sent again, the recipients keep their read
status, and a new priority moves their unread To-dos.

Its audience can change too, and its recipients follow: people who come into it
get a recipient row and a To-do; people who leave it lose their unread
To-do and, unless they read it, their recipient row. An audience without
anyone in it is refused with the error on its field
(`Next.Systems.Announcement.Model.validate_audience/2`).

`announcement` is the copy the change was made on, such as the one a form
opened. Returns `{:error, :changed_since_loaded}` when the announcement was
saved since that copy was loaded, so two forms can't undo each other's
changes, and `{:error, :already_published}` when the copy was loaded before
it was published. The row is locked and checked in the same transaction as
the update.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
