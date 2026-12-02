defmodule MicaSaasWeb.HealthControllerTest do
  # Raises the Logger level, which every process shares.
  use MicaSaasWeb.ConnCase, async: false

  import ExUnit.CaptureLog

  alias MicaWeb.HealthController

  describe "get" do
    test "ok", %{conn: conn} do
      conn = HealthController.get(conn, nil)
      assert text_response(conn, 200)
    end

    test "error", %{conn: conn} do
      # Return the database connection so the check query will fail.
      Ecto.Adapters.SQL.Sandbox.checkin(Mica.Repo)
      conn = HealthController.get(conn, nil)
      assert text_response(conn, 500)
    end
  end

  # The local proxy on each host calls the health check about 149 times a minute.
  describe "a request to the health check" do
    setup do
      # The test config logs only errors; the request lines are info and debug.
      level = Logger.level()
      Logger.configure(level: :debug)
      on_exit(fn -> Logger.configure(level: level) end)
    end

    test "answers as before, without a request log line", %{conn: conn} do
      log =
        capture_log(fn ->
          conn = get(conn, "/.status/health")
          assert text_response(conn, 200) == "ok"
          assert get_resp_header(conn, "content-type") == ["text/plain"]
        end)

      refute log =~ "/.status/health"
      refute log =~ "HealthController"
    end

    test "that fails logs its Sent line as an error", %{conn: conn} do
      # Return the database connection so the check query will fail.
      Ecto.Adapters.SQL.Sandbox.checkin(Mica.Repo)

      log =
        capture_log(fn ->
          conn = get(conn, "/.status/health")
          assert text_response(conn, 500) == "error connecting to database"
        end)

      assert log =~ ~r/\[error\] Sent 500 in/
    end

    test "is not counted by AppSignal", %{conn: conn} do
      conn = get(conn, "/.status/health")

      assert Appsignal.Metadata.name(conn) == "MicaWeb.HealthController#get"
      assert ignored_by_appsignal?(conn)
    end

    test "leaves other requests logged and counted", %{conn: conn} do
      log = capture_log(fn -> assert get(conn, "/.status/features").status == 200 end)

      assert log =~ "GET /.status/features"
      assert log =~ "Sent 200"
      assert log =~ "Processing with MicaWeb.FeaturesController.get/2"

      refute ignored_by_appsignal?(get(conn, "/.status/features"))
    end
  end

  defp ignored_by_appsignal?(conn) do
    Appsignal.Metadata.name(conn) in Application.get_env(:appsignal, :config)[:ignore_actions]
  end
end
