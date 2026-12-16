# `Next.Systems.Study.Template`
[🔗](https://github.com/eyra/mono/blob/main/next/systems/study/template.ex#L1)

The settings every study template shares: a questionnaire assignment as in the
Questionnaire template (`Systems.Assignment.TemplateQuestionnaire`), whose
participants a panel provisions on the assignment itself (panel CSV import,
`Systems.Assignment.PanelImport`), so without a pool, recruitment link,
paid slots or Contributions tab.

The workflow library offers the questionnaire block; for a member of an
organisation with a survey host, the assignment's CMS adds a block per survey host
after it (`Systems.Alliance.Public.add_library_items/2`). It does so only because
`tabs/0` opts in with the Workflow flag `:survey_hosts`; without it no template
offers them (`Systems.Assignment.Private.workflow_config/2`). Likewise only the
Participants flag `:panel_import` offers the panel CSV import
(`Systems.Assignment.PanelImport.may_import?/3`).

A template module implements `Systems.Assignment.TemplateExtension` and delegates
`Systems.Assignment.Template` to these functions, giving only its title and
Audience.

# `currency`

# `runtime_config`

# `tabs`

# `workflow_config`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
