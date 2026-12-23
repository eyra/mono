# `Systems.Crew.Public`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/crew/_public.ex#L1)

# `active?`

# `apply_member`

# `apply_member_with_role`

# `auth_module`

# `cancel`

# `cancel`

# `cancel_task`

# `complete_task`

Completes a pending task, for every participant-driven completion: a tool that reports
it done, a callback page, a click. A task at an Alliance is refused
(`{:error, :signed_result_required}`): only the result the Alliance signed completes it,
through `complete_task(task, :signed_result)` from `Systems.Alliance.Public.record_result/2`.
Every way to complete a task comes through here, so no page or event can complete such a
task without a verified result.

# `complete_task!`

# `completed_tasks`

# `count_members`

# `count_participants`

# `count_participants_finished`

# `count_pending_tasks`

# `count_tasks`

# `create_member_task`

Creates `user`'s task with `identifier` for `member`, but only while the member is still
active; otherwise returns nil. A participant's page reads the member before it creates
their tasks lazily, and a panel import may deactivate that member in between
(`Systems.Assignment.PanelImport`). The import holds the crew row `FOR UPDATE`, so this
first takes it `FOR KEY SHARE` and then reads the member again: a task is never created
for a member an import has just deactivated, and a task created first makes the import
keep the member. Both take the crew lock first, so they can't deadlock.

# `create_task`

# `create_task!`

# `delete_task`

# `ensure_member_with_role`

Makes the user an active member of the crew with the given role. Safe to call
repeatedly and concurrently: existing rows are kept as they are.

# `expire_member`

# `expire_tasks_by_template`

Expires all tasks of the crew whose identifier contains every element of
`task_template`. Returns the number of expired tasks.

# `expired_member?`

# `expired_pending_started_tasks`

# `get!`

# `get_expired_member`

# `get_member`

# `get_member!`

# `get_member_including_expired`

# `get_task`

# `get_task!`

# `list`

# `list_members`

# `list_tasks`

# `list_tasks_for_user`

# `make_task_unavailable`

Ends a pending task without completing it (the survey host couldn't let the participant
take it): the participant can't start it again, and it counts as finished. A task that
isn't pending stays as it is.

# `mark_expired`

  Marks members & tasks as expired when:
  - expire_at is in the past
  - started_at is nil

# `mark_expired_debug`

# `member`

# `member?`

# `multi_update`

# `multi_update`

# `pending_tasks_query`

# `prepare`

# `print_auth_roles`

# `public_id`

# `reset_member`

# `reset_member`

Resets an (expired) member and revives its expired tasks.

Pass `revive?:`, a function that gets each expired task, to revive only the
tasks it returns true for; the others stay expired.

# `reset_member!`

# `start_task`

# `started?`

# `subject`

# `task_status_counts_by_user`

Returns a `%{user_id => count}` map of tasks in `status_list` on the
given crew, grouped by the task's owner. Non-expired tasks only.
Missing keys mean zero.

# `tasks_finished?`

# `update_task`

# `user_finished?`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
