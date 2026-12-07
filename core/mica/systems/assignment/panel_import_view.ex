defmodule Systems.Assignment.PanelImportView do
  @moduledoc """
  "Import participants" on an assignment whose questionnaire tasks go to a panel's survey
  host (`Systems.Assignment.PanelImport`): the operator picks the panel's CSV, sees what the
  import will do, confirms, and sees what it did. Past imports are listed below.

  The file is read in memory and never stored; only its hash is kept in the audit. Every
  step checks on the server that the user may import (`PanelImport.may_import?/3`).
  """
  use MicaWeb, :live_component_fabric
  use Gettext, backend: MicaWeb.Gettext

  import Frameworks.Pixel.FileSelector, only: [file_selector: 1]

  alias Frameworks.Pixel.Button
  alias Frameworks.Pixel.Text
  alias Systems.Assignment
  alias Systems.Assignment.PanelImport

  # A panel's members fit in far less; an import holds the crew lock while it applies
  @max_file_size 2_000_000

  @impl true
  def update(%{id: id, assignment: assignment, user: user, panel: panel}, socket) do
    {
      :ok,
      socket
      |> assign(id: id, assignment: assignment, user: user, panel: panel)
      |> init_state()
      |> allow_csv_upload()
      |> assign_imports()
    }
  end

  defp init_state(%{assigns: %{step: _}} = socket), do: socket

  defp init_state(socket),
    do: assign(socket, step: :select, file_name: nil, errors: [], pending: nil, result: nil)

  defp allow_csv_upload(%{assigns: %{uploads: %{csv: _}}} = socket), do: socket

  defp allow_csv_upload(socket) do
    allow_upload(socket, :csv,
      accept: ~w(.csv),
      max_entries: 1,
      max_file_size: @max_file_size,
      auto_upload: true,
      progress: &handle_progress/3
    )
  end

  defp assign_imports(%{assigns: %{assignment: assignment}} = socket) do
    assign(socket, imports: PanelImport.list_imports(assignment))
  end

  def handle_progress(:csv, %{done?: true} = entry, socket) do
    content =
      consume_uploaded_entry(socket, entry, fn %{path: path} -> {:ok, File.read!(path)} end)

    {:noreply, socket |> assign(file_name: entry.client_name) |> prepare(content)}
  end

  def handle_progress(:csv, _entry, socket), do: {:noreply, socket}

  defp prepare(%{assigns: %{assignment: assignment, panel: panel}} = socket, content) do
    if authorized?(socket) do
      with {:ok, rows} <- PanelImport.parse(content),
           :ok <- PanelImport.check(panel, rows) do
        pending = %{
          rows: rows,
          file_name: socket.assigns.file_name,
          file_hash: :crypto.hash(:sha256, content) |> Base.encode16(case: :lower),
          previewed: PanelImport.preview(assignment, panel, rows)
        }

        assign(socket, step: :preview, errors: [], pending: pending, result: nil)
      else
        {:error, errors} -> rejected(socket, errors)
      end
    else
      forbidden(socket)
    end
  end

  defp rejected(socket, errors),
    do: assign(socket, step: :invalid, errors: errors, pending: nil, result: nil)

  @impl true
  # A file LiveView refuses (too large, not a .csv) never uploads: say why, and drop it so
  # the operator can pick another file
  def handle_event("change", _payload, %{assigns: %{uploads: %{csv: config}}} = socket) do
    case Enum.find(config.entries, &(not &1.valid?)) do
      nil ->
        {:noreply, socket}

      entry ->
        reason =
          if :too_large in upload_errors(config, entry), do: :too_large, else: :not_accepted

        {:noreply,
         socket
         |> cancel_upload(:csv, entry.ref)
         |> assign(file_name: entry.client_name)
         |> rejected([%{row: nil, reason: reason, value: nil}])}
    end
  end

  def handle_event("cancel", _payload, socket) do
    {:noreply, assign(socket, step: :select, file_name: nil, errors: [], pending: nil)}
  end

  def handle_event(
        "confirm",
        _payload,
        %{assigns: %{assignment: assignment, panel: panel, user: user, pending: pending}} =
          socket
      )
      when is_map(pending) do
    if authorized?(socket) do
      case PanelImport.commit(assignment, panel, user, pending) do
        {:ok, import} ->
          {:noreply,
           socket
           |> assign(step: :done, pending: nil, result: import)
           |> assign_imports()}

        {:error, [%{reason: _} | _] = errors} ->
          {:noreply, rejected(socket, errors)}

        {:error, _reason} ->
          {:noreply, rejected(socket, [%{row: nil, reason: :not_applied, value: nil}])}
      end
    else
      {:noreply, forbidden(socket)}
    end
  end

  def handle_event("confirm", _payload, socket), do: {:noreply, socket}

  # The assignment's panel is worked out again, in case its questionnaire tasks changed
  defp authorized?(%{assigns: %{user: user, assignment: assignment, panel: panel}}) do
    PanelImport.panel(assignment) == {:ok, panel} and
      PanelImport.may_import?(user, assignment, panel)
  end

  defp forbidden(socket) do
    assign(socket,
      step: :invalid,
      pending: nil,
      errors: [%{row: nil, reason: :forbidden, value: nil}]
    )
  end

  @doc "The message for a reason `PanelImport.parse/1` rejected a file."
  def error_message(%{row: nil, reason: reason, value: value}), do: message(reason, value)

  def error_message(%{row: row, reason: reason, value: value}),
    do:
      dgettext("eyra-assignment", "panel_import.error.row",
        row: row,
        message: message(reason, value)
      )

  defp message(:not_utf8, _),
    do: dgettext("eyra-assignment", "panel_import.error.not_utf8")

  defp message(:no_header, _),
    do: dgettext("eyra-assignment", "panel_import.error.no_header")

  defp message(:missing_sub_column, _),
    do: dgettext("eyra-assignment", "panel_import.error.missing_sub_column")

  defp message(:unknown_column, column),
    do: dgettext("eyra-assignment", "panel_import.error.unknown_column", column: column)

  defp message(:repeated_column, column),
    do: dgettext("eyra-assignment", "panel_import.error.repeated_column", column: column)

  defp message(:unreadable, _),
    do: dgettext("eyra-assignment", "panel_import.error.unreadable")

  defp message(:wrong_field_count, _),
    do: dgettext("eyra-assignment", "panel_import.error.wrong_field_count")

  defp message(:empty_sub, _),
    do: dgettext("eyra-assignment", "panel_import.error.empty_sub")

  defp message(:invalid_sub, sub),
    do: dgettext("eyra-assignment", "panel_import.error.invalid_sub", sub: sub)

  defp message(:duplicate_sub, sub),
    do: dgettext("eyra-assignment", "panel_import.error.duplicate_sub", sub: sub)

  defp message(:case_conflict, sub),
    do: dgettext("eyra-assignment", "panel_import.error.case_conflict", sub: sub)

  defp message(:too_many_rows, max),
    do: dgettext("eyra-assignment", "panel_import.error.too_many_rows", max: max)

  defp message(:too_large, _),
    do: dgettext("eyra-assignment", "panel_import.error.too_large")

  defp message(:not_accepted, _),
    do: dgettext("eyra-assignment", "panel_import.error.not_accepted")

  defp message(:not_applied, _),
    do: dgettext("eyra-assignment", "panel_import.error.not_applied")

  defp message(:forbidden, _),
    do: dgettext("eyra-assignment", "panel_import.error.forbidden")

  defp count(summary, key), do: Map.get(summary, key, 0)

  defp imported_by(%Assignment.PanelImportModel{imported_by: %{email: email}}), do: email
  defp imported_by(_import), do: "–"

  @impl true
  def render(assigns) do
    ~H"""
    <div data-testid="panel-import">
      <Text.title3><%= dgettext("eyra-assignment", "panel_import.title") %></Text.title3>
      <Text.body><%= dgettext("eyra-assignment", "panel_import.description") %></Text.body>
      <.spacing value="S" />

      <%= if @step in [:select, :invalid, :done] do %>
        <.file_selector
          id={"#{@id}_csv"}
          file_key={:csv}
          uploads={@uploads}
          placeholder={dgettext("eyra-assignment", "panel_import.placeholder")}
          select_button={dgettext("eyra-assignment", "panel_import.select.button")}
          replace_button={dgettext("eyra-assignment", "panel_import.select.button")}
          target={@myself}
        />
      <% end %>

      <%= if @step == :invalid do %>
        <.spacing value="S" />
        <div data-testid="panel-import-errors">
          <Text.body_medium color="text-warning">
            <%= dgettext("eyra-assignment", "panel_import.rejected", file: @file_name || "") %>
          </Text.body_medium>
          <ul class="list-disc pl-6">
            <%= for error <- @errors do %>
              <li><Text.body><%= error_message(error) %></Text.body></li>
            <% end %>
          </ul>
        </div>
      <% end %>

      <%= if @step == :preview do %>
        <div data-testid="panel-import-preview">
          <Text.body_medium><%= dgettext("eyra-assignment", "panel_import.preview.title", file: @pending.file_name) %></Text.body_medium>
          <.summary summary={@pending.previewed} />
          <.spacing value="S" />
          <div class="flex flex-row gap-4">
            <Button.dynamic
              action={%{type: :send, event: "confirm", target: @myself}}
              face={%{type: :primary, label: dgettext("eyra-assignment", "panel_import.confirm.button")}}
            />
            <Button.dynamic
              action={%{type: :send, event: "cancel", target: @myself}}
              face={%{type: :secondary, label: dgettext("eyra-assignment", "panel_import.cancel.button")}}
            />
          </div>
        </div>
      <% end %>

      <%= if @step == :done do %>
        <.spacing value="S" />
        <div data-testid="panel-import-result">
          <Text.body_medium><%= dgettext("eyra-assignment", "panel_import.result.title") %></Text.body_medium>
          <.summary summary={@result.applied} />
        </div>
      <% end %>

      <%= if @imports != [] do %>
        <.spacing value="M" />
        <div data-testid="panel-import-history">
          <Text.body_medium><%= dgettext("eyra-assignment", "panel_import.history.title") %></Text.body_medium>
          <ul class="pl-0">
            <%= for import <- @imports do %>
              <li>
                <Text.body>
                  <%= dgettext("eyra-assignment", "panel_import.history.item",
                    at: Calendar.strftime(import.inserted_at, "%Y-%m-%d %H:%M UTC"),
                    by: imported_by(import),
                    file: import.file_name || "",
                    hash: String.slice(import.file_hash, 0, 12),
                    added: count(import.applied, "added") + count(import.applied, "reactivated"),
                    deactivated: count(import.applied, "deactivated"),
                    ended: count(import.applied, "ended"),
                    kept: count(import.applied, "kept_started")
                  ) %>
                </Text.body>
              </li>
            <% end %>
          </ul>
        </div>
      <% end %>
    </div>
    """
  end

  attr(:summary, :map, required: true)

  defp summary(assigns) do
    ~H"""
    <ul class="list-disc pl-6" data-testid="panel-import-summary">
      <li><Text.body><%= summary_line(:added, @summary) %></Text.body></li>
      <%= if count(@summary, "reactivated") > 0 do %>
        <li><Text.body><%= summary_line(:reactivated, @summary) %></Text.body></li>
      <% end %>
      <%= if count(@summary, "relabeled") > 0 do %>
        <li><Text.body><%= summary_line(:relabeled, @summary) %></Text.body></li>
      <% end %>
      <%= if count(@summary, "ended") > 0 do %>
        <li><Text.body><%= summary_line(:ended, @summary) %></Text.body></li>
      <% end %>
      <li><Text.body><%= summary_line(:deactivated, @summary) %></Text.body></li>
      <li><Text.body><%= summary_line(:kept_started, @summary) %></Text.body></li>
    </ul>
    """
  end

  defp summary_line(:added, summary) do
    n = count(summary, "added")

    dngettext(
      "eyra-assignment",
      "panel_import.summary.added.one",
      "panel_import.summary.added.other",
      n
    )
  end

  defp summary_line(:reactivated, summary) do
    n = count(summary, "reactivated")

    dngettext(
      "eyra-assignment",
      "panel_import.summary.reactivated.one",
      "panel_import.summary.reactivated.other",
      n
    )
  end

  defp summary_line(:relabeled, summary) do
    n = count(summary, "relabeled")

    dngettext(
      "eyra-assignment",
      "panel_import.summary.relabeled.one",
      "panel_import.summary.relabeled.other",
      n
    )
  end

  defp summary_line(:ended, summary) do
    n = count(summary, "ended")

    dngettext(
      "eyra-assignment",
      "panel_import.summary.ended.one",
      "panel_import.summary.ended.other",
      n
    )
  end

  defp summary_line(:deactivated, summary) do
    n = count(summary, "deactivated")

    dngettext(
      "eyra-assignment",
      "panel_import.summary.deactivated.one",
      "panel_import.summary.deactivated.other",
      n
    )
  end

  defp summary_line(:kept_started, summary) do
    n = count(summary, "kept_started")

    dngettext(
      "eyra-assignment",
      "panel_import.summary.kept_started.one",
      "panel_import.summary.kept_started.other",
      n
    )
  end
end
