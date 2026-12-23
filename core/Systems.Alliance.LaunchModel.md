# `Systems.Alliance.LaunchModel`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/alliance/launch_model.ex#L1)

One launch of a participant's task at an Alliance: the launch token's `jti`, the
questionnaire it named, and when it expires. A result names its launch, so Next can check
that the result comes from the Alliance it launched and is about the same participant.

The token's `sub` isn't kept here: it lives only in the satellite of the Alliance's
sign-in (`Alliance.Public.sub/2`), so deleting that satellite removes it everywhere while
the launch and its results stay.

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
  task: term(),
  task_id: term(),
  user: term(),
  user_id: term()
}
```

# `changeset`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
