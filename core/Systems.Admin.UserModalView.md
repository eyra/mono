# `Systems.Admin.UserModalView`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/admin/user_modal_view.ex#L1)

The dialog of a user on Admin → Users, opened from the row's menu button. It
manages, one tab each (Account first):

- Account: activate or deactivate the account; make a participant a creator.
- Profiles (when the SaaS offers some, `Mica.SaaS.profiles/0`): each switched
  on or off.
- Licenses (creators only): Publish and Pay-in, each switched on or off, with
  an end date picked from a period or a custom date. Saving goes through
  `License.Public.save/4`, which only system admins pass.

Account and profile changes apply at once; licenses on Save. Every event
checks that the current user is a system admin.

# `consume_event`

# `get_model`

# `handle_consumed_event`

# `handle_info`

# `hide_modal`

# `modal_id`

# `observe_view_model`

# `present_modal`

# `put_info_flash`

# `put_saved_info_flash`

# `put_updated_info_flash`

# `update_view_model`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
