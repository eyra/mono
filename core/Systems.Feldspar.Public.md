# `Systems.Feldspar.Public`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/feldspar/_public.ex#L1)

# `auth_module`

# `donated?`

Whether a donation from the user for the workflow item was ever stored.

# `get_public_url`

# `get_tool!`

# `log_donated`

Logs the Monitor event that the user's donation for the workflow item is stored.
The caller skips testers, as for the other performance events.

# `prepare_tool`

# `print_auth_roles`

# `remove`

# `store`

# `warn_if_no_donation`

Logs a warning when the user's Feldspar app for the workflow item ended normally while no
donation of theirs for it was ever stored. Testers are skipped. The line names the
assignment, the workflow item, the platform class and the number of participants who
started the item in the last 24 hours, never the participant.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
