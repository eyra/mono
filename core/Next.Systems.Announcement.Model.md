# `Next.Systems.Announcement.Model`
[🔗](https://github.com/eyra/mono/blob/main/next/systems/announcement/model.ex#L1)

An announcement written by a system admin for a group of creators or for
specific people. The body is the HTML of the rich-text editor (Trix), stored
cleaned (`Frameworks.Pixel.RichText.clean/1`).

A draft is saved as it is typed, so its title, summary and body may be
empty (`""`); publishing requires them (`publish_changeset/2`), and once it
is published a save may not empty them.

The audience is what the admin chose: `audience` is `:group` for creators,
narrowed by `audience_filters` (licenses, `Next.Systems.Announcement.Public.audience_filters/0`),
or `:people` for the creators in `audience_user_ids`. A draft keeps it, so it
opens again with the same group or list. It stays editable once published.

`recipient_ids` is who it reaches: resolved from the audience when it is
published (`Next.Systems.Announcement.Public.publish_announcement/1`) and
again each time a published announcement's audience changes
(`Next.Systems.Announcement.Public.update_announcement/2`). It can be long,
so reads leave it out unless they select it.

`last_emailed_at` and `last_emailed_count` say when the announcement was
last emailed to its recipients, and to how many
(`Next.Systems.Announcement.Public.send_email/1`).

# `audience_fields`

The fields that make up the audience.

# `audiences`

# `changeset`

The changes of a save. Empty text is kept as `""` in a draft; a published
announcement requires its title, summary and body.

# `copy`

A new, unsaved announcement with the kind, title, summary, body and priority
of `announcement`, and nothing else: no author, audience, publication or email.

# `fields`

The fields a save can change.

# `kinds`

# `preload_graph`

# `priorities`

# `publish_changeset`

The checks of Publish on `announcement` as saved: a title, summary and body,
and someone in the audience (`recipient_count`). Each error is on its field:
`:audience_user_ids` for specific people without anyone, `:audience` for a
group without anyone in it.

# `validate_audience`

Adds the error of an audience without anyone in it (`recipient_count` 0):
on `:audience_user_ids` for specific people, on `:audience` for a group.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
