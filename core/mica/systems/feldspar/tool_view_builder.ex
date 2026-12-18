defmodule Systems.Feldspar.ToolViewBuilder do
  use Gettext, backend: MicaWeb.Gettext

  @participant_task_salt "feldspar participant_task"

  @doc """
  Builds view model for Feldspar tool view.

  ## Parameters
  - tool: The Feldspar tool model
  - assigns: Contains presentation data, an opaque recovery context and an optional
    start screen description from the host. With `autostart: true` in the live context
    the host has shown its own start screen, and the app starts without this one,
    unless a previous attempt didn't finish: then this start screen shows its notice.
    The notice is the warning box with Report when the recovery context has a `report`,
    and the box with the support email otherwise; after Report (`reported?: true`) the
    warning box confirms the report.
  """
  def view_model(
        tool,
        %{
          title: title,
          icon: icon,
          recovery: %{scope: scope, on_entry: on_entry} = recovery
        } = assigns
      ) do
    fill? = in_modal?(assigns)
    {app_view, error} = build_app_view(tool, fill?, assigns)
    loading = Map.get(assigns, :loading, false) or Map.get(assigns, :preparing, false)

    unfinished_attempt? = Map.get(assigns, :unfinished_attempt?, false)

    %{
      tool: tool,
      title: title,
      icon: normalize_icon(icon),
      description:
        Map.get(assigns, :description) || dgettext("eyra-feldspar", "tool.description"),
      recovery:
        build_recovery(unfinished_attempt?, recovery, Map.get(assigns, :reported?, false)),
      recovery_id: "feldspar-recovery-#{Base.url_encode64(scope, padding: false)}",
      recovery_scope: scope,
      recovery_on_entry: on_entry,
      button: build_button(loading, assigns),
      app_view: app_view,
      autostart?: autostart?(assigns) and not unfinished_attempt?,
      fill?: fill?,
      error: error
    }
  end

  # Optional, so not a dependency of the view: hosts that don't set it get the start screen
  defp autostart?(%{live_context: %{data: %{autostart: true}}}), do: true
  defp autostart?(_assigns), do: false

  # In a modal the app fills the modal body and lays itself out
  defp in_modal?(%{live_nest: %{modal: %{}}}), do: true
  defp in_modal?(_assigns), do: false

  # Optional too: a host without one sends no participant_task in live-init
  defp participant_task(%{live_context: %{data: %{participant_task: task}}}) when is_binary(task),
    do: opaque_participant_task(task)

  defp participant_task(_assigns), do: nil

  # Every Tool shares the origin a Tool saves its state on, so it gets a keyed hash of the
  # host's id: the same for the same id on every node and after a deploy, and no id to read
  defp opaque_participant_task(task) do
    key =
      Plug.Crypto.KeyGenerator.generate(secret_key_base(), @participant_task_salt,
        cache: Plug.Crypto.Keys
      )

    :crypto.mac(:hmac, :sha256, key, task)
    |> binary_part(0, 16)
    |> Base.url_encode64(padding: false)
  end

  defp secret_key_base, do: Mica.SaaS.endpoint().config(:secret_key_base)

  defp build_recovery(false, _recovery, _reported?), do: nil

  # The warning box (Flux 10590780839): below 1024px it names the likely cause, from
  # 1024px only asks to report; the view switches by width, not by device
  defp build_recovery(true, %{report: report}, false) when is_map(report) do
    %{
      report?: true,
      reported?: false,
      title: dgettext("eyra-feldspar", "recovery.report.title"),
      narrow_description: dgettext("eyra-feldspar", "recovery.report.narrow"),
      wide_description: dgettext("eyra-feldspar", "recovery.report.wide"),
      cta_label: dgettext("eyra-feldspar", "recovery.report")
    }
  end

  defp build_recovery(true, %{report: report}, true) when is_map(report) do
    %{
      report?: true,
      reported?: true,
      title: dgettext("eyra-feldspar", "recovery.reported.title"),
      description: dgettext("eyra-feldspar", "recovery.reported.description")
    }
  end

  defp build_recovery(true, %{support_url: support_url}, _reported?) do
    %{
      title: dgettext("eyra-feldspar", "recovery.title"),
      description: dgettext("eyra-feldspar", "recovery.description"),
      cta_label: dgettext("eyra-feldspar", "recovery.support"),
      cta_action: %{type: :http_get, to: support_url, testid: "feldspar-recovery-support"}
    }
  end

  defp build_button(loading, assigns) do
    %{
      action: %{type: :send, event: "prepare_start"},
      face: %{type: :primary, label: dgettext("eyra-feldspar", "tool.button"), loading: loading},
      enabled?: Map.get(assigns, :recovery_checked, false) and not loading,
      testid: "feldspar-start"
    }
  end

  defp build_app_view(%{archive_ref: nil}, _fill?, _assigns) do
    {nil, dgettext("eyra-feldspar", "tool.archive.not.configured")}
  end

  defp build_app_view(%{id: id, archive_ref: archive_ref}, fill?, assigns) do
    {LiveNest.Element.prepare_live_component(
       "feldspar_app_view_#{id}",
       Systems.Feldspar.AppView,
       key: "feldspar_tool_#{id}",
       url: archive_ref <> "/index.html",
       locale: Gettext.get_locale(MicaWeb.Gettext),
       attempt_id: Map.get(assigns, :attempt_id),
       participant_task: participant_task(assigns),
       upload_context: build_upload_context(assigns),
       fill: fill?
     ), nil}
  end

  defp build_upload_context(assigns) do
    %{
      assignment_id: Map.get(assigns, :assignment_id),
      task: Map.get(assigns, :workflow_item_id),
      participant: Map.get(assigns, :participant),
      group: normalize_icon(Map.get(assigns, :icon)),
      panel_info: Map.get(assigns, :panel_info)
    }
  end

  defp normalize_icon(nil), do: nil
  defp normalize_icon(icon) when is_binary(icon), do: String.downcase(icon)
  defp normalize_icon(icon) when is_atom(icon), do: icon |> Atom.to_string() |> String.downcase()
end
