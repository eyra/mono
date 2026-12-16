# `Systems.Assignment.PanelImportView`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/assignment/panel_import_view.ex#L1)

"Import participants" on an assignment whose questionnaire tasks go to a panel's survey
host (`Systems.Assignment.PanelImport`): the operator picks the panel's CSV, sees what the
import will do, confirms, and sees what it did.

The file is read in memory and never stored, and an import is not recorded. Every step
checks on the server that the user may import (`PanelImport.may_import?/3`).

# `add_child`

# `async`

# `auth_module`

# `compose`

# `compose_child`

# `compose_element`

# `error_message`

The message for a reason `PanelImport.parse/1` rejected a file.

# `handle_info`

# `handle_progress`

# `print_auth_roles`

# `reset_fabric`

# `update_child`

# `version`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
