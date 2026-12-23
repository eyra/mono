# `Systems.Assignment.CrewTaskHelpers`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/assignment/crew_task_helpers.ex#L1)

# `socket`

```elixir
@type socket() :: Phoenix.LiveView.Socket.t()
```

# `handle_tool_completed`

```elixir
@callback handle_tool_completed(socket()) :: socket()
```

# `handle_tool_initialized`

```elixir
@callback handle_tool_initialized(socket()) :: socket()
```

# `build_member_work_items`

The work items of `member`, as the page read them before it creates their tasks lazily.
None when a task can't be created because the member is no longer active, as for someone
who isn't a member: a panel import may deactivate them in between
(`Crew.Public.create_member_task/4`).

# `build_work_items`

Builds work_items list from assignment for the given user.
Each work_item is a tuple {workflow_item, task}.

# `get_icon`

# `get_participant`

Get participant from panel_info (external panel) or crew member's public_id.

Looks for panel_info in multiple locations:
1. Directly in assigns[:panel_info]
2. In the live_context.data[:panel_info]

# `map_item`

# `participant_task`

Identifies one participant's task: their crew task, which belongs to the assignment's
own crew. It stays the same across reloads and tabs, and differs for another
participant, another task and another assignment, a copy included. The Feldspar tool
view gives a Tool a keyed hash of it, not the id.

# `recovery_context`

The recovery context of the participant's task: the scope of its attempts, and how its
start page reaches support after an unfinished attempt. With the `participant_report`
flag on, `report` is the context of a participant report (`Assignment.ParticipantReport`)
and the start page offers Report; otherwise it's nil and the start page offers the
support email.

# `singleton?`

# `task_status`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
