defmodule Systems.Assignment.ParticipantReport.AppSignal do
  @moduledoc """
  Sends a participant report to AppSignal as an occurrence of one error incident: the
  error `Systems.Assignment.ParticipantReport.Error` ("Participant report") with the
  action "Participant report", in the namespace `participant_report`. A fixed error and
  action make every report an occurrence of the same incident; the namespace lets a
  notifier alert support on each one.
  """
  @behaviour Systems.Assignment.ParticipantReport

  alias Systems.Assignment.ParticipantReport

  @name "Participant report"
  @namespace "participant_report"

  @impl ParticipantReport
  def send_report(tags) do
    Appsignal.send_error(%ParticipantReport.Error{}, [], fn span ->
      span
      |> Appsignal.Span.set_name(@name)
      |> Appsignal.Span.set_namespace(@namespace)
      |> Appsignal.Span.set_sample_data("tags", tags)
    end)
  end
end
