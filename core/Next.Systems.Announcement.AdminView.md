# `Next.Systems.Announcement.AdminView`
[🔗](https://github.com/eyra/mono/blob/main/next/systems/announcement/admin_view.ex#L1)

The Announcements tab on the Admin page: the list of announcements. A row
opens its announcement on its page (`Next.Systems.Announcement.ComposePage`).
New announcement creates a draft and opens it; Copy on a row creates a
draft with that announcement's kind, priority and text and opens it.

Only system admins with the `announcements` flag on see the list
(`@vm.allowed?`); every event checks both again.

# `consume_event`

# `dependencies`

# `get_model`

# `handle_consumed_event`

# `handle_info`

# `hide_modal`

# `observe_view_model`

# `present_modal`

# `put_info_flash`

# `put_saved_info_flash`

# `put_updated_info_flash`

# `update_view_model`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
