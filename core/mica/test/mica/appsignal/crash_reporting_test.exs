defmodule Mica.AppSignal.CrashReportingTest do
  # Mocks Appsignal.Tracer, which every process shares.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog
  import Mock

  describe "a crashed process" do
    test "is reported to AppSignal as a background error" do
      with_mock Appsignal.Tracer, [:passthrough], [] do
        capture_log(fn ->
          {:ok, pid} = Task.start(fn -> raise "boom" end)
          ref = Process.monitor(pid)
          assert_receive {:DOWN, ^ref, :process, ^pid, _reason}

          assert_reported(pid)
        end)
      end
    end
  end

  describe "a LiveView" do
    test "reports a crash in its callbacks and in its components" do
      for event <- [
            [:phoenix, :live_view, :mount],
            [:phoenix, :live_view, :handle_params],
            [:phoenix, :live_view, :handle_event],
            [:phoenix, :live_view, :render],
            [:phoenix, :live_component, :handle_event],
            [:phoenix, :live_component, :update]
          ] do
        assert handled_by?(event ++ [:exception], Appsignal.Phoenix.LiveView), inspect(event)
      end
    end
  end

  describe "an Oban job" do
    test "reports every error" do
      assert handled_by?([:oban, :job, :exception], Appsignal.Oban)
      assert Appsignal.Config.report_oban_errors() == "all"
    end
  end

  # The error backend handles the crash report in the Logger's process, after
  # the crashed process is gone.
  defp assert_reported(pid, retries \\ 50)

  defp assert_reported(pid, 0) do
    assert_called(Appsignal.Tracer.create_span("background_job", nil, pid: pid))
  end

  defp assert_reported(pid, retries) do
    if called(Appsignal.Tracer.create_span("background_job", nil, pid: pid)) do
      :ok
    else
      Process.sleep(10)
      assert_reported(pid, retries - 1)
    end
  end

  defp handled_by?(event, module) do
    event
    |> :telemetry.list_handlers()
    |> Enum.any?(&match?({^module, _}, &1.id))
  end
end
