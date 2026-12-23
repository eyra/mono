# `Next.Frameworks.E2E.PanelFixtures`
[🔗](https://github.com/eyra/mono/blob/main/next/systems/e2e/panel_fixtures.ex#L1)

The researcher of the E2E spec for a panel's CSV import (UC-SENSE-12).

The import needs a questionnaire at a panel's survey host (an Alliance with a
panel sign-in, `Account.Auth.Methods.expose_sub_methods/0`) of an organisation
the researcher is a member of, and the Eyra study template needs the Eyra
organisation (identifier `eyra`). Only Eyra's test survey host counts, the
Alliance with key `eyra-reference` that the Eyra study's "Questionnaire (test)"
block offers, so the spec never imports into a real panel. Where the Eyra organisation has it, the researcher becomes its member
and starts without projects; elsewhere `setup/1` returns no fixtures and the
spec skips.

# `setup`

Resets the researcher and returns what the spec needs, or nothing (see the
moduledoc). A reset that fails returns `panel_fixture_error`, so the spec
fails instead of skipping, while the other E2E specs keep their fixtures.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
