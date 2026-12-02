# `Systems.Admin.LicensesModalViewBuilder`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/admin/licenses_modal_view_builder.ex#L1)

ViewBuilder for the Licenses dialog (`Systems.Admin.LicensesModalView`).

One item per license in `License.Public.licenses/0`, each with its state and
end date, and what support changed in the dialog (`draft`): switched on or
off, the period picked, a custom date. Each item carries the change saving
it makes (`change`): `:none`, `{:on, end_date}`, `:off`, or `{:error, reason}`
when it can't be saved yet. Errors show once support tried to save
(`show_errors?`).

# `view_model`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
