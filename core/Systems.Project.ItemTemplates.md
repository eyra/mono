# `Systems.Project.ItemTemplates`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/project/item_templates.ex#L1)

# `allowed?`

Whether `user` may choose `template` and create an item from it. The create
dialog and `Systems.Project.Assembly.create_item/4` both ask this. An unknown
template is allowed for no one.

# `allowed?`

The rule for one entry of the create dialog: its feature flag is on and its
Audience allows `user`.

# `contains`

# `labels`

# `labels_for`

Selector labels of the templates `user` may choose (`allowed?/2`): the built-in
ones, then the ones the SaaS adds.

# `name`

Name of a built-in template or of an assignment template added by the SaaS.

# `schema_values`
*macro* 

# `translate`

# `values`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
