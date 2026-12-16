# `Next.Systems.Profile.System`
[🔗](https://github.com/eyra/mono/blob/main/next/systems/profile/_system.ex#L1)

Profiles in the native app. A user can have several (`Systems.Account.User`'s
`profiles`), and they decide the app's Home (`Profile.HomeBFFPage`, in place of
Mica's Home): each profile, a `Profile.Kind`, adds its part.

A user gets a profile by signing in through Centerdata (`liss`, `Next.Systems.Liss`),
by the domain of their email address (`eyra` for @eyra.co, `Profile.Public`), or from a
system admin in a user's dialog on Admin → Users. It offers `eyra`; `Liss.System`
offers `liss`.

# `account_tabs`

# `admin_panels`

# `assignment_templates`

# `audience_selectors`

# `bff_pages`

# `children`

# `desktop_sections`

# `directors`

# `feature_flags`

# `grants`

# `migrations_path`

# `notifiers`

# `notify_channels`

# `oban_crons`

# `oban_queues`

# `override_bff_pages`

# `override_routes`

# `profiles`

# `project_items`

# `rate_quotas`

# `routes`

# `seeds`

# `sign_in_handoffs`

# `signal_handlers`

# `tools`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
