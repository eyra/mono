# `Systems.License.Reason`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/license/reason.ex#L1)

The reasons `License.Public.check/4` refuses an action with, as the person
who acts reads them: what is missing (`text/1`) and who can help with what
(`help/1`): the helpdesk, or for a researcher list the pool's manager.

# `t`

```elixir
@type t() ::
  :no_research_institute
  | {:no_license, Systems.License.Model.license()}
  | {:license_ended, Systems.License.Model.license()}
  | {:not_on_researcher_list,
     %Systems.Pool.Model{
       __meta__: term(),
       archived: term(),
       auth_node: term(),
       auth_node_id: term(),
       currency: term(),
       currency_id: term(),
       director: term(),
       icon: term(),
       id: term(),
       inserted_at: term(),
       name: term(),
       org: term(),
       org_id: term(),
       submissions: term(),
       target: term(),
       updated_at: term(),
       virtual_icon: term()
     }}
  | {:no_pool_manager,
     %Systems.Pool.Model{
       __meta__: term(),
       archived: term(),
       auth_node: term(),
       auth_node_id: term(),
       currency: term(),
       currency_id: term(),
       director: term(),
       icon: term(),
       id: term(),
       inserted_at: term(),
       name: term(),
       org: term(),
       org_id: term(),
       submissions: term(),
       target: term(),
       updated_at: term(),
       virtual_icon: term()
     }}
```

# `help`

Who to ask, and for what, when `reason` is the only one.

# `help_several`

What to ask the helpdesk for, when there are several reasons.

# `text`

What is missing, in one short sentence.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
