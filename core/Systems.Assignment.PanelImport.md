# `Systems.Assignment.PanelImport`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/assignment/panel_import.ex#L1)

Enrolls a panel's members on an assignment by CSV, by the panel contract
(`core/docs/architecture/panels/contract.md`, §1.1) and
`core/docs/architecture/panels/csv-import.md`.

The CSV is the truth for the assignment's participants of that panel: an import adds the
members it lists, makes deactivated ones active again, updates their labels, and
deactivates the participants it leaves out, except those who already started. It never
deletes a participant, and never changes a user that already exists.

The flow: `parse/1` validates the whole file, `preview/3` shows what the import would do,
and `commit/4` applies it in one transaction, working the change out again at that moment.

An assignment's panel is the sign-in of the Alliance its questionnaire tasks go to
(`panel/1`); only that panel's members are enrolled, found by the `sub` of its sign-in.

# `error`

```elixir
@type error() :: %{row: pos_integer() | nil, reason: atom(), value: String.t() | nil}
```

A reason a file is rejected, for the row it is about (`nil` for the file or its header).
Rows are numbered as in the file, the header being row 1.

# `panel`

```elixir
@type panel() :: %{method: atom(), org_id: integer()}
```

The panel of an assignment: its sign-in method and the organisation it belongs to.

# `row`

```elixir
@type row() :: %{sub: String.t(), label: String.t() | nil, row: pos_integer()}
```

A valid row: the member's `sub`, the operator's label and its row in the file.

# `check`

```elixir
@spec check(panel(), [row()]) :: :ok | {:error, [error()]}
```

Checks parsed rows against the panel's members Next knows: a `sub` that differs only in
letter case from a known member's `sub` is refused (`:case_conflict`). Sign-in tells them
apart, but their `<name>+<sub>` addresses would be the same, so one person could get two
accounts or none.

# `commit`

```elixir
@spec commit(Ecto.Schema.t(), panel(), [row()]) :: {:ok, map()} | {:error, term()}
```

Applies an import in one transaction, working out the change again at that moment, so a
participant who started after the preview is kept. Returns the change applied
(`report/1`), or `{:error, reason}` when nothing was applied. An import is not recorded:
there is no import history.

# `may_import?`

```elixir
@spec may_import?(Systems.Account.User.t() | nil, Ecto.Schema.t(), panel()) ::
  boolean()
```

Whether `user` may import the panel's members on the assignment: its template offers the
import (Participants flag `:panel_import`), and `user` is an operator of the assignment
(who may edit it) who is a member of the panel's organisation.

# `member_sub`

```elixir
@spec member_sub(Ecto.Schema.t(), integer()) :: String.t() | nil
```

The `sub` the assignment's data knows `user_id` by: the one an import enrolled them with,
the id the panel's own sign-in gives them (`PanelParticipantModel`, `enrolled_sub`).
`nil` for a participant who joined another way. The participant export reads the same
column (`Assignment.Queries.participant_query/1`).

# `panel`

```elixir
@spec panel(Ecto.Schema.t()) :: {:ok, panel()} | {:error, :no_panel | :several_panels}
```

The panel whose members the assignment enrolls: the sign-in of the Alliance its
questionnaire tasks go to, when that sign-in finds members by `sub` (a provider with
`get_user_by_sub/1`). `{:error, :no_panel}` when no task goes to such an Alliance,
`{:error, :several_panels}` when tasks go to more than one panel.

# `parse`

```elixir
@spec parse(binary()) :: {:ok, [row()]} | {:error, [error()]}
```

Parses and validates a whole CSV file (RFC 4180, UTF-8 with an optional BOM, a header row,
columns in any order, LF or CRLF). Rejected, with every error found: a missing `sub`
column, an unknown or repeated column, a row that can't be read, an empty `sub`, a `sub`
the panel's sign-in would always refuse (`Account.Auth.valid_member_sub?/1`), and a `sub`
listed twice, also in other letter case: their addresses would be the same at sign-in.
Blank lines are skipped. A file of more than 50,000 members is rejected: an import applies
in a single transaction.

# `preview`

```elixir
@spec preview(Ecto.Schema.t(), panel(), [row()]) :: map()
```

What importing `rows` would do now (`report/1`): the members to add, those to make active
again, those whose label changes, the participants to deactivate, and those kept because
they already started.

# `report`

A plan as shown before and after an import: the number of members per change
(`"added"`, `"reactivated"`, `"relabeled"`, `"unchanged"`, `"ended"`: listed but their
participation ended another way, left as it is, `"deactivated"`, `"kept_started"`: left
out but engaged), and under `"subs"` the members' subs per change, all but unchanged.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
