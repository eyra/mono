defmodule Systems.Assignment.PanelInfoTest do
  use ExUnit.Case, async: true

  alias Systems.Assignment.PanelInfo

  defp conn, do: Plug.Test.init_test_session(Plug.Test.conn(:get, "/"), %{})

  defp info(participant), do: %{panel: :affiliate, redirect_url: nil, participant: participant}

  test "each assignment keeps its own info" do
    conn = conn() |> PanelInfo.put(1, info("p-1")) |> PanelInfo.put(2, info("p-2"))

    assert PanelInfo.get(conn, 1) == info("p-1")
    assert PanelInfo.get(conn, 2) == info("p-2")
    assert PanelInfo.get(conn, 3) == nil
  end

  test "entering an assignment again replaces its info" do
    conn = conn() |> PanelInfo.put(1, info("p-1")) |> PanelInfo.put(1, info("p-1b"))

    assert PanelInfo.get(conn, 1) == info("p-1b")
  end

  test "keeps the info of the five assignments entered last, so the session cookie stays small" do
    conn = Enum.reduce(1..6, conn(), &PanelInfo.put(&2, &1, info("p-#{&1}")))
    assert PanelInfo.get(conn, 1) == nil
    assert PanelInfo.get(conn, 2) == info("p-2")

    # Entering 2 again makes it the last entered, so 3 goes when another comes
    conn = conn |> PanelInfo.put(2, info("p-2")) |> PanelInfo.put(7, info("p-7"))
    assert PanelInfo.get(conn, 2) == info("p-2")
    assert PanelInfo.get(conn, 3) == nil
  end

  test "a session from before the info was per assignment has none for any assignment" do
    conn = Plug.Test.init_test_session(Plug.Test.conn(:get, "/"), %{panel_info: info("old")})
    assert PanelInfo.get(conn, 1) == nil

    conn = PanelInfo.put(conn, 1, info("p-1"))
    assert PanelInfo.get(conn, 1) == info("p-1")
  end

  test "reads a LiveView session" do
    %{private: %{plug_session: session}} = PanelInfo.put(conn(), 1, info("p-1"))

    assert PanelInfo.get(session, 1) == info("p-1")
    assert PanelInfo.get(%{}, 1) == nil
    assert PanelInfo.get(nil, 1) == nil
  end
end
