# `Next.Systems.Announcement.ComposePage`
[🔗](https://github.com/eyra/mono/blob/main/next/systems/announcement/compose_page.ex#L1)

The page of an announcement for admins, `/admin/announcement/:id`, opened
from the list on the Admin page, where New announcement and Copy create the
draft it opens (`Next.Systems.Announcement.AdminView`).

Every change is saved at once, as elsewhere in Next, before and after
publishing: the fields and the audience (a group of creators, optionally
only those with a license, or specific people added by email). Once
published, changes show to the recipients right away, and a changed
audience gives newcomers a To-do and takes the unread one from who leaves
(`Next.Systems.Announcement.Public.update_announcement/2`).

A draft has one button, Publish: it publishes to the audience as saved, or
shows below each field what Publish still needs
(`Next.Systems.Announcement.Public.publish_announcement/1`). A published
announcement has Send email instead, which emails its recipients the
current text and can be used again
(`Next.Systems.Announcement.Public.send_email/1`).

Only system admins open it, and only while the `announcements` flag is on;
every event checks both again.

# `auth_module`

# `consume_event`

# `handle_close_modal`

# `handle_consumed_event`

# `handle_hide_modal`

# `handle_present_modal`

# `handle_resize`

# `hide_modal`

# `observe_view_model`

# `present_modal`

# `print_auth_roles`

# `put_info_flash`

# `put_saved_info_flash`

# `put_updated_info_flash`

# `update_actions`

# `update_menus`

# `update_menus`

# `update_view_model`

# `version`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
