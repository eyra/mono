# `Systems.Pool.Public`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/pool/_public.ex#L1)

# `add_participant!`

# `add_researcher`

Puts `user` on the pool's researcher list, records that `invited_by` invited
them and gives them the `Pool.NextActions.CreateStudies` To-do. Dispatches
`{:pool, :researchers_updated}`.

Returns `{:error, :forbidden}` when `invited_by` can't manage the pool and
`{:error, :participant_account}` when `user` isn't a researcher account. A user
already on the list stays on it unchanged.

# `add_to_pool`

# `add_user_to_panl_pool`

# `auth_module`

# `can_manage?`

Whether `user` can manage `pool` from the Pool Admin page.

System admins can manage any pool. Otherwise the user must be an owner
of the org that the pool belongs to.

# `copy`

# `count_eligitable_users`

# `create!`

# `get`

# `get!`

# `get_by_name`

# `get_by_names`

# `get_by_org_slug`

The active pool whose name gives `slug` in the organisation whose identifier
is `[slug]`, such as the pool "Citizens" in the organisation `["citizens"]`, or
nil when there isn't exactly one. An archived pool, or a pool in an archived
organisation, isn't found.

Unlike `get_by_slug/1`, an owner of another organisation can't make their
pool match by renaming it: an organisation's identifier is unique and only
system admins change it.

# `get_by_slug`

# `get_by_submission!`

# `get_or_create_budget`

# `get_panl`

# `get_submission!`

# `get_tag`

# `list`

# `list_active`

# `list_by_director`

# `list_by_org`

# `list_by_orgs`

# `list_by_participant`

# `list_directors`

# `list_owned`

# `list_participant_ids`

# `list_participants`

# `list_participants_with_added_at`

Like `list_participants/2` but returns `{user, added_at}` tuples where
`added_at` is the timestamp at which the `:participant` role was granted
on the pool's auth_node.

# `list_researchers`

The researchers on the pool's researcher list, oldest first, each as
`%{user: user, invited_by: user | nil, invited_at: naive_datetime}`. Both
users come with their profile. `invited_by` is nil when no one is recorded,
for instance when the inviting account was deleted.

# `list_submissions`

# `list_submissions`

# `participant?`

# `prepare_submission`

# `print_auth_roles`

# `published_status`

# `remove_participant`

# `remove_researcher`

Takes `user` off the pool's researcher list, records that `removed_by` removed
them and clears their `Pool.NextActions.CreateStudies` To-do. Dispatches
`{:pool, :researchers_updated}`.

Returns `{:error, :forbidden}` when `removed_by` can't manage the pool. A user
who isn't on the list changes nothing.

# `researcher?`

Whether `user` is on the pool's researcher list: the `:beneficiary` role on the
pool's own auth node. Managing the pool or a role elsewhere doesn't count.
The pool can also be given by slug, found with `get_by_org_slug/1`; a pool
that isn't found, also an archived one or one in an archived organisation,
has no one on its list.

# `researcher_account?`

Whether `user` is a researcher account, the only kind of account that can be
put on a pool's researcher list.

# `select`

# `submit`

# `target_achieved?`

# `update`

# `update!`

# `update_pool_participations`

# `wallet_related?`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
