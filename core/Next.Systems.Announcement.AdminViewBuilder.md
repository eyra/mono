# `Next.Systems.Announcement.AdminViewBuilder`
[🔗](https://github.com/eyra/mono/blob/main/next/systems/announcement/admin_view_builder.ex#L1)

View model of the Announcements tab: every announcement, newest first, each
with the path of the page that opens it
(`Next.Systems.Announcement.ComposePage`) and its Copy button, and the New
announcement button (`Next.Systems.Announcement.AdminView` handles both).
Only system admins with the `announcements` flag on get announcements
(`allowed?`).

# `view_model`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
