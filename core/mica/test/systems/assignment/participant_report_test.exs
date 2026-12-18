defmodule Systems.Assignment.ParticipantReportTest do
  use Mica.DataCase, async: false

  import Mox

  alias Systems.Assignment
  alias Systems.Assignment.MockParticipantReportSink
  alias Systems.Crew

  setup :verify_on_exit!

  setup do
    sink = Mica.Env.get(:participant_report_sink)
    Mica.Env.put(:participant_report_sink, MockParticipantReportSink)

    on_exit(fn ->
      if sink,
        do: Mica.Env.put(:participant_report_sink, sink),
        else: Application.delete_env(:mica, :participant_report_sink)
    end)

    Systems.Rate.TestHelper.wait_out_window_end(60 * 60)

    assignment = Assignment.Factories.create_assignment_with_feldspar_tool()
    user = Factories.insert!(:member)
    assignment = Assignment.Factories.add_participant(assignment, user)
    [{workflow_item, task}] = Assignment.CrewTaskHelpers.build_work_items(assignment, user)
    %{public_id: crew_member_id} = Crew.Public.member(assignment.crew, user)

    %{
      assignment: assignment,
      user: user,
      workflow_item: workflow_item,
      task: task,
      crew_member_id: crew_member_id,
      report: Assignment.ParticipantReport.context(assignment, user, workflow_item, task)
    }
  end

  test "sends one report tagged with only Next's own ids", context do
    %{assignment: assignment, user: user, workflow_item: item, task: task} = context
    test_pid = self()

    expect(MockParticipantReportSink, :send_report, fn tags -> send(test_pid, {:report, tags}) end)

    assert :sent =
             Assignment.Public.send_participant_report(context.report, %{
               tool_id: 7,
               platform: "ios"
             })

    assert_received {:report, tags}

    assert tags == %{
             assignment_id: assignment.id,
             workflow_item_id: item.id,
             crew_task_id: task.id,
             user_id: user.id,
             crew_member_id: context.crew_member_id,
             tool_id: 7,
             platform: "ios",
             tester: false
           }
  end

  test "keeps only tool_id and platform from the host, so it can't replace an id or add one",
       %{user: user, task: task, report: report} do
    test_pid = self()

    expect(MockParticipantReportSink, :send_report, fn tags -> send(test_pid, {:report, tags}) end)

    Assignment.Public.send_participant_report(report, %{
      user_id: -1,
      crew_task_id: -1,
      email: "someone@example.org",
      tool_id: 7
    })

    assert_received {:report, tags}
    assert %{user_id: user_id, crew_task_id: crew_task_id, tool_id: 7} = tags
    assert {user_id, crew_task_id} == {user.id, task.id}
    refute Map.has_key?(tags, :email)
  end

  test "sends the report when the assignment was deleted while its page was open",
       %{assignment: assignment, user: user, report: report} do
    test_pid = self()

    expect(MockParticipantReportSink, :send_report, fn tags -> send(test_pid, {:report, tags}) end)

    Mica.Repo.delete!(assignment)

    assert :sent = Assignment.Public.send_participant_report(report, %{})
    assert_received {:report, %{user_id: user_id} = tags}
    assert user_id == user.id
    refute Map.has_key?(tags, :crew_member_id)
  end

  test "marks a tester's report as a test", %{assignment: assignment, user: user, report: report} do
    Assignment.Factories.add_tester(assignment, user)
    test_pid = self()

    expect(MockParticipantReportSink, :send_report, fn tags -> send(test_pid, {:report, tags}) end)

    assert :sent = Assignment.Public.send_participant_report(report, %{})
    assert_received {:report, %{tester: true}}
  end

  test "sends 3 reports per participant per crew task per hour, and nothing above that",
       context do
    %{assignment: assignment, user: user, workflow_item: item, task: task, report: report} =
      context

    test_pid = self()

    stub(MockParticipantReportSink, :send_report, fn tags ->
      send(test_pid, {:report, tags.crew_task_id})
    end)

    assert [:sent, :sent, :sent, :rate_limited] =
             Enum.map(1..4, fn _ -> Assignment.Public.send_participant_report(report, %{}) end)

    for _ <- 1..3, do: assert_received({:report, _})
    refute_received {:report, _}

    other_task = Crew.Public.create_task!(assignment.crew, [user], ["other"])
    other_report = Assignment.ParticipantReport.context(assignment, user, item, other_task)

    assert :sent = Assignment.Public.send_participant_report(other_report, %{})
    assert_received {:report, other_task_id}
    assert other_task_id == other_task.id
    refute other_task_id == task.id
  end
end
