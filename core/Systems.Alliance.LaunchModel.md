# `Systems.Alliance.LaunchModel`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/alliance/launch_model.ex#L1)

One launch of a participant's task at an Alliance: the launch token's `jti`, the `sub` and
questionnaire it named, and when it expires. A result names its launch, so Next can check
that the result comes from the Alliance it launched and is about the same participant.

A launch belongs to the participant's user: deleting the account deletes their launches
and results, and with them the Alliance's `sub` for that person.

# `t`

```elixir
@type t() :: %Systems.Alliance.LaunchModel{
  __meta__: term(),
  alliance: term(),
  alliance_id: term(),
  expires_at: term(),
  id: term(),
  inserted_at: term(),
  jti: term(),
  questionnaire_id: term(),
  results: term(),
  sub: term(),
  task: term(),
  task_id: term(),
  user: term(),
  user_id: term()
}
```

# `changeset`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
