defmodule Systems.Alliance.UnavailableResultError do
  @moduledoc """
  The error Next reports to AppSignal when a survey host ends a task with `unavailable`
  (`Systems.Alliance.Public.record_result/2`), so an alert goes out. Next accepts the
  result and the task counts as finished, but no host is expected to send one.
  """
  defexception message: "Survey host reported unavailable"
end
