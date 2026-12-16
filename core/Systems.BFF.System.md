# `Systems.BFF.System`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/bff/_system.ex#L1)

The backend for frontend (BFF) of the native apps: `GET /bff/page/:page`
answers `{"blocks": [...], "markup": [...]}` for a page of the mica-bff spec.
Systems serve the pages through `c:Mica.System.bff_pages/0`; the blocks and markup
are the `Systems.BFF.Blocks.*` modules, generated at compile time by the mica_bff
dependency. The app sends the spec version it implements in
the `x-bff-spec` header, which is only recorded for now.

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
