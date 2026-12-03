defmodule Mica.AppSignal.LiveView do
  @moduledoc """
  Attaches AppSignal's LiveView instrumentation (`Appsignal.Phoenix.LiveView`),
  so a crash in mount, handle_params, handle_event or render, or in a live
  component, is reported with the view it happened in.

  AppSignal names a handle_event span after the event, `"View#handle_event
  (event)"`, and tags it with it. The event name is whatever the client sends,
  so anyone could create AppSignal actions, and error incidents, at will. Its two
  handle_event start handlers are swapped for ones that leave the event out:
  `"View#handle_event"`.
  """

  @handle_event_starts [
    [:phoenix, :live_view, :handle_event, :start],
    [:phoenix, :live_component, :handle_event, :start]
  ]

  def attach do
    Appsignal.Phoenix.LiveView.attach()

    for event <- @handle_event_starts do
      _ = :telemetry.detach({Appsignal.Phoenix.LiveView, event})
      _ = :telemetry.attach({__MODULE__, event}, event, &__MODULE__.handle_event_start/4, nil)
    end

    :ok
  end

  def handle_event_start([:phoenix, :live_view | _] = event, measurements, metadata, config) do
    Appsignal.Phoenix.LiveView.handle_live_view_event_start(
      event,
      measurements,
      without_event(metadata),
      config
    )
  end

  def handle_event_start([:phoenix, :live_component | _] = event, measurements, metadata, config) do
    Appsignal.Phoenix.LiveView.handle_live_component_event_start(
      event,
      measurements,
      without_event(metadata),
      config
    )
  end

  defp without_event(metadata), do: Map.put(metadata, :event, nil)
end
