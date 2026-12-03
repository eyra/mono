defmodule Mica.AppSignal.LiveViewTest do
  # Mocks Appsignal.Span, which every process shares.
  use ExUnit.Case, async: false

  import Mock

  @event "made-up-by-the-client"

  test "a LiveView's handle_event span is named without the client's event name" do
    with_mock Appsignal.Span, [:passthrough], [] do
      :telemetry.execute(
        [:phoenix, :live_view, :handle_event, :start],
        %{system_time: System.system_time()},
        %{socket: %Phoenix.LiveView.Socket{view: Some.View}, event: @event, params: %{}}
      )

      assert span_names() == ["Some.View#handle_event"]
    end
  end

  test "a live component's handle_event span is named without the client's event name" do
    with_mock Appsignal.Span, [:passthrough], [] do
      :telemetry.execute(
        [:phoenix, :live_component, :handle_event, :start],
        %{system_time: System.system_time()},
        %{
          socket: %Phoenix.LiveView.Socket{view: Some.View},
          component: Some.Component,
          event: @event,
          params: %{}
        }
      )

      assert span_names() == ["Some.Component#handle_event"]
    end
  end

  test "a handle_event span gets no event attribute" do
    with_mock Appsignal.Span, [:passthrough], [] do
      :telemetry.execute(
        [:phoenix, :live_view, :handle_event, :start],
        %{system_time: System.system_time()},
        %{socket: %Phoenix.LiveView.Socket{view: Some.View}, event: @event, params: %{}}
      )

      refute Enum.any?(call_history(Appsignal.Span), &event_in_args?/1)
    end
  end

  defp span_names do
    for {_pid, {Appsignal.Span, :set_name, [_span, name]}, _result} <-
          call_history(Appsignal.Span),
        do: name
  end

  defp event_in_args?({_pid, {_module, _function, args}, _result}),
    do: Enum.any?(args, &(is_binary(&1) and String.contains?(&1, @event)))
end
