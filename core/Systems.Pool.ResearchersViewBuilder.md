# `Systems.Pool.ResearchersViewBuilder`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/pool/researchers_view_builder.ex#L1)

ViewBuilder for `Pool.ResearchersView`, the Researchers tab on the pool admin
page. Feeds `Account.PeopleEditorComponent`:
- people: the researchers on the pool's list, oldest first
- info: who invited each researcher and when
- find_user: the exact-email lookup on the server; an account that isn't a
  researcher account comes back as the message that only researcher accounts
  can be invited
- empty_message: the explanation shown while the list is empty

The list and the lookup are only for whoever can manage the pool, checked
again on every refresh and every lookup: someone whose manage rights went
while the tab is open gets no new list and finds nobody.

# `view_model`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
