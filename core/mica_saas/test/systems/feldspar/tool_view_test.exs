defmodule MicaSaas.Systems.Feldspar.ToolViewTest do
  use MicaSaasWeb.ConnCase, async: false
  import Phoenix.LiveViewTest
  import ExUnit.CaptureLog
  import Frameworks.Signal.TestHelper
  import Mox

  alias Frameworks.Concept.LiveContext
  alias Mica.Repo
  alias Systems.{Assignment, Crew, Feldspar, Monitor, Workflow}
  alias Systems.Assignment.CrewPageToolViewHelper
  alias Systems.Assignment.MockParticipantReportSink

  setup %{conn: conn} = test_context do
    isolate_signals()
    tool = Factories.insert!(:feldspar_tool, %{archive_ref: "https://example.com/app"})
    tool_ref = Factories.insert!(:tool_ref, %{feldspar_tool: tool})
    tool_ref = Repo.preload(tool_ref, Workflow.ToolRefModel.preload_graph(:down))
    user = Factories.insert!(:member)

    context =
      %{
        title: "Test Feldspar App",
        icon: "TikTok",
        tool_ref: tool_ref,
        assignment_id: 123,
        participant: "test_participant",
        workflow_item_id: 456,
        description: Map.get(test_context, :description),
        autostart: Map.get(test_context, :autostart, false),
        current_user: user,
        recovery: %{
          scope: "external-run/opaque-scope",
          on_entry: Map.get(test_context, :on_entry, :check),
          support_url: "mailto:support@eyra.co?subject=Help"
        }
      }
      |> Map.merge(Map.take(test_context, [:participant_task]))
      |> LiveContext.new()

    %{view: mount_tool_view(conn, context), conn: conn, context: context, tool: tool}
  end

  test "does not mount an iframe until checking recovery and explicitly starting", %{view: view} do
    refute has_element?(view, "iframe")
    refute has_element?(view, "[phx-click='prepare_start']")
    assert has_element?(view, "img[src*='tiktok_square.svg']")

    render_click(view, "start", %{attempt_id: Ecto.UUID.generate()})
    refute has_element?(view, "iframe")

    render_hook(view, "feldspar_recovery_checked", %{unfinished: false})
    assert has_element?(view, "[phx-click='prepare_start']")
    refute has_element?(view, "iframe")

    render_click(view, "prepare_start")
    refute has_element?(view, "iframe")
    render_hook(view, "start", %{attempt_id: Ecto.UUID.generate()})
    assert has_element?(view, "iframe")

    render_hook(view, "feldspar_event", %{
      __type__: "CommandSystemEvent",
      name: "initialized"
    })

    assert has_element?(view, "[data-testid='app-container'].block")
    assert has_element?(view, "[data-testid='start-container'].hidden")
  end

  test "an unfinished attempt adds a recovery block to the start screen while a new attempt loads",
       %{view: view} do
    render_hook(view, "feldspar_recovery_checked", %{unfinished: true})

    assert has_element?(
             view,
             "[data-testid='feldspar-recovery'] a[data-testid='feldspar-recovery-support'][href='mailto:support@eyra.co?subject=Help']"
           )

    assert has_element?(view, "[data-testid='start-container']", "Test Feldspar App")
    assert has_element?(view, "[phx-click='prepare_start']")
    refute has_element?(view, "iframe")

    render_click(view, "prepare_start")
    render_hook(view, "start", %{attempt_id: Ecto.UUID.generate()})
    assert has_element?(view, "iframe")
    assert has_element?(view, "[data-testid='feldspar-recovery']")
    assert has_element?(view, "[data-testid='feldspar-start'] .prism-button--loading")

    render_hook(view, "feldspar_event", %{__type__: "CommandSystemEvent", name: "initialized"})
    assert has_element?(view, "[data-testid='start-container'].hidden")
  end

  @tag on_entry: :clear_previous
  test "an entry that clears old recovery still allows a deliberate new attempt", %{view: view} do
    render_hook(view, "feldspar_recovery_checked", %{unfinished: false})

    refute has_element?(view, "[data-testid='feldspar-recovery']")
    refute has_element?(view, "iframe")
    assert has_element?(view, "[data-testid='feldspar-start'][phx-click='prepare_start']")

    render_click(view, "prepare_start")
    render_hook(view, "start", %{attempt_id: Ecto.UUID.generate()})

    assert has_element?(view, "iframe")
  end

  test "the start screen shows the default description", %{view: view} do
    assert has_element?(view, "[data-testid='start-container']", "donate your data")
  end

  @tag description: "You are about to start a test."
  test "the start screen shows the description from the host", %{view: view} do
    assert has_element?(view, "[data-testid='start-container']", "You are about to start a test.")
    refute has_element?(view, "[data-testid='start-container']", "donate your data")
  end

  @tag autostart: true
  test "with autostart, the start screen is left out", %{view: view} do
    assert has_element?(view, "[data-testid='feldspar-autostart']")
    refute has_element?(view, "[data-testid='feldspar-start']")
  end

  @tag autostart: true
  test "with autostart, the app starts once recovery is checked", %{view: view} do
    render_hook(view, "feldspar_recovery_checked", %{unfinished: false})
    assert_push_event(view, "feldspar:prepare", %{id: _})

    render_hook(view, "start", %{attempt_id: Ecto.UUID.generate()})
    assert has_element?(view, "iframe")
  end

  # After a reload or a crash the modal reopens; the notice must be readable before a
  # new attempt, as on the vertical list's start screen
  @tag autostart: true
  test "with autostart, an unfinished attempt shows the start screen with its notice instead",
       %{view: view} do
    render_hook(view, "feldspar_recovery_checked", %{unfinished: true})

    refute_push_event(view, "feldspar:prepare", %{id: _})
    assert has_element?(view, "[data-testid='feldspar-recovery']")
    assert has_element?(view, "[data-testid='feldspar-start'][phx-click='prepare_start']")
    refute has_element?(view, "[data-testid='feldspar-autostart']")
  end

  @tag participant_task: "81234"
  test "the app gets a hash of the host's participant_task for live-init, not the id", %{
    view: view
  } do
    start(view)

    assert participant_task(view) =~ ~r/\A[A-Za-z0-9_-]{22}\z/
    refute participant_task(view) =~ "81234"
  end

  @tag participant_task: "81234"
  test "the app gets the same participant_task after a reload", %{
    view: view,
    conn: conn,
    context: context
  } do
    start(view)
    reloaded = mount_tool_view(conn, context)
    start(reloaded)

    assert participant_task(reloaded) == participant_task(view)
  end

  test "without a participant_task from the host, the app gets none", %{view: view} do
    start(view)

    assert has_element?(view, "[phx-hook='FeldsparApp']")
    refute has_element?(view, "[data-participant-task]")
  end

  test "without autostart, checking recovery doesn't start the app", %{view: view} do
    render_hook(view, "feldspar_recovery_checked", %{unfinished: false})
    render_hook(view, "start", %{attempt_id: Ecto.UUID.generate()})

    refute has_element?(view, "iframe")
  end

  describe "when the app ends" do
    @iphone "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 NextApp/1.4.0 iOS"

    setup %{context: context} do
      # The test config logs errors only
      level = Logger.level()
      Logger.configure(level: :warning)
      on_exit(fn -> Logger.configure(level: level) end)

      assignment = Assignment.Factories.create_assignment(31, 0, :online)

      item =
        Factories.insert!(:workflow_item, %{workflow: assignment.workflow, title: "Donate"})

      %{current_user: user} = context.data
      Assignment.Public.add_participant!(assignment, user)
      {:ok, public_id} = Assignment.Public.participant_id(assignment, user)

      context =
        LiveContext.extend(context, %{
          assignment_id: assignment.id,
          workflow_item_id: item.id,
          participant: public_id,
          platform: :ios
        })

      %{
        context: context,
        assignment: assignment,
        item: item,
        user: user
      }
    end

    test "without a donation, logs a warning that names no participant", %{
      conn: conn,
      context: context,
      assignment: assignment,
      item: item,
      user: user
    } do
      for _ <- 1..2, do: Monitor.Public.log({item, :started, user})
      Monitor.Public.log({item, :started, Factories.insert!(:member)})
      view = conn |> mount_tool_view(context) |> tap(&start/1)

      log = capture_log(fn -> exit_app(view, 0) end)

      # The whole line, so nothing else (no participant, user or crew task) is in it
      assert Regex.scan(~r/\[Feldspar\.NoDonation\][^\n]*/, log) == [
               [
                 "[Feldspar.NoDonation] Task ended without a donation, " <>
                   "assignment_id=#{assignment.id} task=#{item.id} platform=ios started_24h=2"
               ]
             ]
    end

    # Only the crew page, the root view, can read the user agent; the tool view is nested in it
    test "on the crew page, the tool view gets the platform from the request", %{
      conn: conn,
      context: context,
      user: user
    } do
      conn = Plug.Conn.put_req_header(conn, "user-agent", @iphone)
      {:ok, conn: conn, user: user} = login(user, %{conn: conn})
      assignment = CrewPageToolViewHelper.create_assignment(context.data.tool_ref, user)
      {:ok, crew_page, _html} = live(conn, ~m"/assignment/#{assignment.id}")
      tool_view = find_tool_view(crew_page)
      start(tool_view)

      assert capture_log(fn -> exit_app(tool_view, 0) end) =~ "platform=ios"
    end

    test "after a donation, logs nothing", %{conn: conn, context: context, item: item, user: user} do
      Feldspar.Public.log_donated(item, user)
      view = conn |> mount_tool_view(context) |> tap(&start/1)

      refute capture_log(fn -> exit_app(view, 0) end) =~ "Feldspar.NoDonation"
    end

    test "a donation from another participant doesn't count", %{
      conn: conn,
      context: context,
      item: item
    } do
      Feldspar.Public.log_donated(item, Factories.insert!(:member))
      view = conn |> mount_tool_view(context) |> tap(&start/1)

      assert capture_log(fn -> exit_app(view, 0) end) =~ "Feldspar.NoDonation"
    end

    test "with a non-zero exit code, logs nothing", %{conn: conn, context: context} do
      view = conn |> mount_tool_view(context) |> tap(&start/1)

      refute capture_log(fn -> exit_app(view, 1) end) =~ "Feldspar.NoDonation"
    end

    test "for a tester, logs nothing", %{
      conn: conn,
      context: context,
      assignment: assignment,
      user: user
    } do
      Crew.Public.apply_member_with_role(assignment.crew, user, :tester)
      view = conn |> mount_tool_view(context) |> tap(&start/1)

      refute capture_log(fn -> exit_app(view, 0) end) =~ "Feldspar.NoDonation"
    end
  end

  defp find_tool_view(view) do
    Enum.find_value(live_children(view), fn
      %{module: Feldspar.ToolView} = child -> child
      child -> find_tool_view(child)
    end)
  end

  defp exit_app(view, code) do
    render_hook(view, "feldspar_event", %{__type__: "CommandSystemExit", code: code, info: ""})
  end

  describe "with a participant report in the recovery context" do
    setup :set_mox_global
    setup :verify_on_exit!

    setup %{conn: conn, context: %LiveContext{data: data}} do
      sink = Mica.Env.get(:participant_report_sink)
      Mica.Env.put(:participant_report_sink, MockParticipantReportSink)

      on_exit(fn ->
        if sink,
          do: Mica.Env.put(:participant_report_sink, sink),
          else: Application.delete_env(:mica, :participant_report_sink)
      end)

      Systems.Rate.TestHelper.wait_out_window_end(60 * 60)

      assignment = Assignment.Factories.create_assignment_with_feldspar_tool()
      assignment = Assignment.Factories.add_participant(assignment, data.current_user)

      [{workflow_item, task}] =
        Assignment.CrewTaskHelpers.build_work_items(assignment, data.current_user)

      report =
        Assignment.ParticipantReport.context(assignment, data.current_user, workflow_item, task)

      # The crew page passes the platform of the user agent (`MicaWeb.Live.Hook.Platform`)
      data = data |> put_in([:recovery, :report], report) |> Map.put(:platform, :ios)
      context = LiveContext.new(data)

      %{view: mount_tool_view(conn, context), report: report}
    end

    test "Report replaces Support and sends one report with the tool's tags", %{
      view: view,
      tool: tool,
      report: report
    } do
      test_pid = self()

      expect(MockParticipantReportSink, :send_report, fn tags ->
        send(test_pid, {:report, tags})
      end)

      render_hook(view, "feldspar_recovery_checked", %{unfinished: true})
      refute has_element?(view, "[data-testid='feldspar-recovery-support']")

      # One box for every width: the narrow text hides from 1024px, the wide one below it
      warning = "[data-testid='feldspar-recovery-warning']"
      assert has_element?(view, warning, "Something went wrong")

      assert has_element?(
               view,
               "#{warning} .lg\\:hidden",
               "Your device may have run out of memory."
             )

      assert has_element?(
               view,
               "#{warning} .hidden.lg\\:inline",
               "report it so we can look into it."
             )

      assert has_element?(
               view,
               "#{warning} button.prism-button--primary.prism-button--warning[data-testid='feldspar-recovery-report']",
               "Report"
             )

      view |> element("[data-testid='feldspar-recovery-report']") |> render_click()

      assert_received {:report, tags}

      assert Map.take(tags, [:crew_task_id, :tool_id, :platform]) ==
               %{crew_task_id: report.crew_task_id, tool_id: tool.id, platform: "ios"}

      assert has_element?(
               view,
               "[data-testid='feldspar-recovery-reported']",
               "Thank you for your report"
             )

      refute has_element?(view, "[data-testid='feldspar-recovery-report']")
      # Green with a check, no longer the warning
      assert has_element?(view, "[data-testid='feldspar-recovery-reported'] svg.text-success")

      refute has_element?(
               view,
               "[data-testid='feldspar-recovery-reported'] img[src*='warning.svg']"
             )

      refute has_element?(view, "[data-testid='feldspar-recovery-warning']")

      render_click(view, "report")
      refute_received {:report, _}

      render_click(view, "prepare_start")
      assert_push_event(view, "feldspar:prepare", %{id: _})
    end

    test "above the rate limit, Report sends nothing and still confirms", %{
      view: view,
      report: report
    } do
      test_pid = self()

      stub(MockParticipantReportSink, :send_report, fn tags -> send(test_pid, {:report, tags}) end)

      for _ <- 1..3, do: Assignment.Public.send_participant_report(report, %{})
      for _ <- 1..3, do: assert_received({:report, _})

      render_hook(view, "feldspar_recovery_checked", %{unfinished: true})
      view |> element("[data-testid='feldspar-recovery-report']") |> render_click()

      refute_received {:report, _}

      assert has_element?(
               view,
               "[data-testid='feldspar-recovery-reported']",
               "Thank you for your report"
             )
    end
  end

  defp mount_tool_view(conn, context) do
    {:ok, view, _html} =
      live_isolated(
        Map.put(conn, :request_path, "/feldspar/tool"),
        Feldspar.ToolView,
        session: %{"live_context" => context}
      )

    view
  end

  defp participant_task(view) do
    [_, participant_task] =
      Regex.run(~r/data-participant-task="([^"]+)"/, render(view))

    participant_task
  end

  defp start(view) do
    render_hook(view, "feldspar_recovery_checked", %{unfinished: false})
    render_click(view, "prepare_start")
    render_hook(view, "start", %{attempt_id: Ecto.UUID.generate()})
  end
end
