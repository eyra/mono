defmodule Systems.Assignment.ParticipantReport.AppSignalTest do
  # Mocks Appsignal and Appsignal.Span, which every process shares.
  use ExUnit.Case, async: false

  import Mock

  alias Systems.Assignment.ParticipantReport

  # Support's notifier and the incident's alert setting depend on these: a renamed
  # namespace or a per-report error or action would split or hide the incident
  test "every report is the same error, action and namespace, with its tags" do
    with_mocks [{Appsignal, [:passthrough], []}, {Appsignal.Span, [:passthrough], []}] do
      ParticipantReport.AppSignal.send_report(%{user_id: 1})
      ParticipantReport.AppSignal.send_report(%{user_id: 2})

      assert_called_exactly(
        Appsignal.send_error(%ParticipantReport.Error{message: "Participant report"}, [], :_),
        2
      )

      assert_called_exactly(Appsignal.Span.set_name(:_, "Participant report"), 2)
      assert_called_exactly(Appsignal.Span.set_namespace(:_, "participant_report"), 2)
      assert_called(Appsignal.Span.set_sample_data(:_, "tags", %{user_id: 1}))
      assert_called(Appsignal.Span.set_sample_data(:_, "tags", %{user_id: 2}))
    end
  end
end
