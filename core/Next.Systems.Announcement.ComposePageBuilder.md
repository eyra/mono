# `Next.Systems.Announcement.ComposePageBuilder`
[🔗](https://github.com/eyra/mono/blob/main/next/systems/announcement/compose_page_builder.ex#L1)

View model of the page of an announcement for admins
(`Next.Systems.Announcement.ComposePage`): the labels of the form, the
audience (a group of creators or specific people, and who that reaches),
draft or published, and once published, what changes do and the Send
email action with when it was last emailed.

Assigns read: `announcement` (the one on the page; the page's model until
the page has opened it), `audience` (`:group` or `:people`),
`audience_filters` (from
`Next.Systems.Announcement.Public.audience_filters/0`), `audience_user_ids`
(the people added), `audience_error` (why a Publish or a save found nobody
in the audience), `compose_notice` (`:already_published` or `:changed_since_loaded`
after a refused save) and `timezone`. The audience assigns default to the
announcement's own.

Only system admins with the `announcements` flag on (`allowed?`) get the
audience or `published`.

# `view_model`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
