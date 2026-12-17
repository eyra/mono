# CSV import

Companion to [`contract.md`](contract.md), Interface 1.1. The contract defines the CSV; this file captures the implementation specifics: validation rules, UX flow, race-condition handling and error reporting.

## Flow

1. **Upload.** Operator clicks "Import participants" on an assignment, picks a CSV file. Only an assignment whose template opts in (Participants flag `:panel_import`, in Next the Centerdata study and Eyra study templates) offers the import, and only to an operator who is a member of the panel's organisation (`Assignment.PanelImport.may_import?/3`).
2. **Validation.** Next parses and validates the file end-to-end (see [Validation](#validation)). If any row fails, the import is rejected with a per-row error list. **All-or-nothing — no partial application.**
3. **Confirmation dialog.** Next computes the diff against the current participant list (a snapshot at upload time) and shows a summary:
   > Importing this CSV will:
   > - Add **N** new participants
   > - Deactivate **M** participants
   > - Keep **K** participants active who could not be deactivated because they have already started
   >
   > [Cancel] [Confirm import]
4. **Commit.** On confirm, Next applies the change inside a transaction. The "already started" check is **re-evaluated at commit time**, not at upload time — between the dialog being shown and the operator clicking Confirm, more participants may have started.
5. **Result summary.** After commit, Next shows what actually happened (which may differ from the preview if more participants started in the meantime).

## Validation

Rejected files (whole import fails):

- Missing required header column (`sub`).
- A repeated `sub` or `label` column.
- A row that can't be read or has a different number of fields than the header.
- Any row with a missing/empty `sub`, or a `sub` the panel's sign-in would always refuse.
- Duplicate `sub` within the file, also when it differs only in letter case.
- A file that isn't UTF-8, has no header, or lists more than 50,000 members.

`label` is optional and free-form; no validation beyond character encoding. Any other column is ignored: a file with extra columns imports exactly as it would without them. Column names match exactly, in lower case and without spaces around them: a header `Label` or `label ` is such an other column, so the import reads every label as empty.

## User and Participant record semantics

- **User record** (one per panel and `sub`): identified by the panel and `sub`, which Next keeps in one place only, the satellite of the panel's sign-in (`centerdata_user` for Centerdata). Either CSV import or sign-in through the panel may **create** this record; an import creates the satellite with only the `sub`, and the member's first sign-in fills in the rest of the same row. **Only sign-in through the panel updates it**: the email becomes `<name>+<sub>@<domain>` from the ID token's email, since members may share one, and follows that email when the panel changes it. If that address is already held by an account other than the one Next found by this `sub`, the sign-in is refused and the accounts are never linked (contract §2). CSV import never touches an existing User record's fields, and never moves a `sub` to another account.
- **Participant record** (one per user-per-assignment): the crew member. Holds `user_id`, the assignment's crew, `label`, status, and `deactivated_at` when an import deactivated them. No `sub`. CSV import creates, updates (`label`), deactivates (expires) and reactivates these, subject to the started-protection rule; it never deletes one. Only a participant an import deactivated is reactivated by a later import; one whose participation ended another way stays ended.
- **Participant id in the data.** The participant export and the names of donated files show a participant by their member ID at the panel, the `sub` from the satellite, when they have one; else by their identifier at the assignment's affiliate; else by their Next id (`Account.Auth.member_sub/1`, `Assignment.Public.participant_identifier/2`). It doesn't depend on how they joined the assignment, and stays the same as long as the account keeps its satellite.
- **Removing a member's satellite** removes their `sub` from Next: their id in the data falls back to the affiliate identifier or the Next id, a result an Alliance sends for them afterwards is refused, and their crew member, launches and results stay. Two things remove it: account deletion (mono#2202, not yet merged), which is also to clear the crew member's label, and a sign-in through another provider with the account's email, which moves the account to that provider (`Account.Auth.transfer/4`). A later import that lists the same `sub` creates a new account; the old account's participation is left as it is.

The Crew model that Next uses internally to manage assignment membership is not exposed to operators — they only see "participants".

## Started-protection rule

A participant is **protected from deactivation** if they have engaged with the assignment after publication (concrete check: a participant session/state record exists). Otherwise they may be freely added, deactivated or reactivated.

If a CSV omits a started participant, Next keeps them; the operator sees this in both the pre-commit preview and the post-commit summary.

## File format

RFC 4180 CSV, UTF-8 (with optional BOM tolerated), header row required, column order arbitrary, both LF and CRLF accepted on import.

## No import history

An import is not recorded: Next keeps no history or audit trail of imports, and doesn't store the file. The operator sees what an import did in the result summary right after it; the participants it leaves behind are the record.
