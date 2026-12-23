# `Next.Systems.Study.Template`
[🔗](https://github.com/eyra/mono/blob/main/next/systems/study/template.ex#L1)

The settings every study template shares: a questionnaire assignment as in the
Questionnaire template (`Systems.Assignment.TemplateQuestionnaire`), whose
participants a panel provisions on the assignment itself (panel CSV import,
`Systems.Assignment.PanelImport`), so without a pool, recruitment link,
paid slots or Contributions tab.

The workflow library offers the questionnaire block, and after it the template's
own survey-host blocks (`survey_host_blocks`, made with
`Systems.Alliance.Public.library_item/3`): each names the Alliance it launches at by
its key, and gives its own title and text, never the Alliance's name. The CMS shows
such a block only to a member of that Alliance's organisation
(`Systems.Assignment.Private.workflow_config/2`). Only the Participants flag
`:panel_import` offers the panel CSV import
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
