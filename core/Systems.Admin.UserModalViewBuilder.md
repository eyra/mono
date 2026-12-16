# `Systems.Admin.UserModalViewBuilder`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/admin/user_modal_view_builder.ex#L1)

ViewBuilder for the user dialog on Admin → Users (`Systems.Admin.UserModalView`):
a tab per part, and the part of the selected tab (`assigns.tab`, Account at first).

- `account`: whether the account is active, with Activate or Deactivate, and
  Make creator for a participant.
- `profiles`: one item per profile the SaaS offers (`Mica.SaaS.profiles/0`), on
  or off; no tab when it offers none.
- `licenses`, for a creator only (no tab otherwise): one item per license in
  `License.Public.licenses/0`, each with its state and end date, and what
  support changed in the dialog (`draft`): switched on or off, the period
  picked, a custom date. Each item carries the change saving it makes
  (`change`): `:none`, `{:on, end_date}`, `:off`, or `{:error, reason}` when it
  can't be saved yet. Errors show once support tried to save (`show_errors?`).

# `view_model`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
