# `Systems.License.Reason`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/license/reason.ex#L1)

The reasons `License.Public.check/4` refuses an action with, as the person
who acts reads them: what is missing and who can help.

# `t`

```elixir
@type t() ::
  :no_research_institute
  | {:no_license, Systems.License.Model.license()}
  | {:license_ended, Systems.License.Model.license()}
```

# `text`

What is missing, and who can help.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
