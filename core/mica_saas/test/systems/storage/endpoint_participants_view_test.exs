defmodule MicaSaas.Systems.Storage.EndpointParticipantsViewTest do
  use MicaSaasWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Systems.Project
  alias Systems.Storage
  alias Systems.Storage.BuiltIn.LocalFS

  setup [:login_as_creator]

  setup %{user: user} do
    initial_config = Application.get_env(:mica, Systems.Storage.BuiltIn)
    Application.put_env(:mica, Systems.Storage.BuiltIn, special: LocalFS)

    {:ok, %{storage_setup: %{endpoint: endpoint}}} =
      Project.Assembly.create("Project", user, :empty)

    %{builtin: %{key: folder}} = Mica.Repo.preload(endpoint, :builtin)

    on_exit(fn ->
      Application.put_env(:mica, Systems.Storage.BuiltIn, initial_config)
      File.rm_rf!(Path.join(LocalFS.get_root_path(), folder))
    end)

    %{folder: folder, endpoint: endpoint}
  end

  test "shows one row per participant", %{conn: conn, folder: folder, endpoint: endpoint} do
    :ok = LocalFS.store(folder, "participant=p1_source=cogflex_key=run1/summary.json", "{}")
    :ok = LocalFS.store(folder, "participant=p1_source=cogflex_key=run2/summary.json", "{}")
    :ok = LocalFS.store(folder, "participant=p2_source=cogflex_key=run1/summary.json", "{}")

    html = render_participants(conn, endpoint)

    assert html =~ "p1"
    assert html =~ "p2"
    assert html =~ ~r|<span class="text-primary">\s*2\s*</span>|
  end

  test "shows the empty description without donations", %{conn: conn, endpoint: endpoint} do
    assert render_participants(conn, endpoint) =~ "No donations stored yet"
  end

  test "shows no participants once the endpoint is emptied", %{
    conn: conn,
    folder: folder,
    endpoint: endpoint
  } do
    :ok = LocalFS.store(folder, "participant=p1_source=cogflex_key=run1/summary.json", "{}")
    {:ok, view, _html} = live(conn, ~m"/storage/endpoint/#{endpoint.id}/content")
    assert render_tab(view) =~ "p1"

    # What the Data tab's Empty does
    {:ok, _} = Storage.Public.delete_files(endpoint)

    # The update reaches the page first; the reload it sends follows that render.
    _ = render(view)
    assert render_tab(view) =~ "No donations stored yet"
  end

  defp render_participants(conn, %Storage.EndpointModel{id: id}) do
    {:ok, view, _html} = live(conn, ~m"/storage/endpoint/#{id}/content")
    render_tab(view)
  end

  defp render_tab(view), do: view |> element(~s([data-testid="participants-view"])) |> render()
end
