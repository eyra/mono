defmodule Next.Systems.Graphite.Switch do
  use Frameworks.Signal.Handler

  alias Frameworks.Utility.EctoHelper
  alias Frameworks.Signal
  alias Next.Systems.Graphite
  alias Systems.Assignment

  @impl true
  def intercept(
        {:project_item, _} = signal,
        %{project_item: %{leaderboard: %{tool: tool}}} = message
      ) do
    if assignment = Assignment.Public.get_by_tool(tool, Assignment.Model.preload_graph(:down)) do
      dispatch!(
        {:assignment, signal},
        Map.merge(message, %{assignment: assignment})
      )
    end

    :ok
  end

  @impl true
  def intercept(
        {:graphite_tool, _} = signal,
        %{graphite_tool: tool, from_pid: from_pid} = message
      ) do
    if assignment = Assignment.Public.get_by_tool(tool, Assignment.Model.preload_graph(:down)) do
      dispatch!(
        {:assignment, signal},
        Map.merge(message, %{assignment: assignment})
      )
    end

    if leaderboard =
         Graphite.Public.get_leaderboard_by_tool(
           tool,
           Graphite.LeaderboardModel.preload_graph(:down)
         ) do
      dispatch!(
        {:graphite_leaderboard, signal},
        Map.merge(message, %{graphite_leaderboard: leaderboard})
      )
    end

    update_tool_view(tool, from_pid)

    :ok
  end

  @impl true
  def intercept(
        {:graphite_tool, _} = signal,
        %{graphite_tool: tool} = message
      ) do
    if assignment = Assignment.Public.get_by_tool(tool, Assignment.Model.preload_graph(:down)) do
      dispatch!(
        {:assignment, signal},
        Map.merge(message, %{assignment: assignment})
      )
    end

    if leaderboard =
         Graphite.Public.get_leaderboard_by_tool(
           tool,
           Graphite.LeaderboardModel.preload_graph(:down)
         ) do
      dispatch!(
        {:graphite_leaderboard, signal},
        Map.merge(message, %{graphite_leaderboard: leaderboard})
      )
    end

    :ok
  end

  @impl true
  def intercept(
        {:graphite_submission, _} = signal,
        %{graphite_submission: submission} = message
      ) do
    tool = EctoHelper.get_assoc(submission, :tool)

    dispatch!(
      {:graphite_tool, signal},
      Map.merge(message, %{graphite_tool: tool})
    )

    :ok
  end

  @impl true
  def intercept(
        {:graphite_leaderboard, _},
        %{graphite_leaderboard: leaderboard, from_pid: from_pid}
      ) do
    update_pages(leaderboard, from_pid)
    :ok
  end

  @impl true
  def intercept(
        {:assignment, _},
        %{assignment: %{special: :benchmark_challenge} = assignment, from_pid: from_pid}
      ) do
    Graphite.Public.list_leaderboards(assignment, Graphite.LeaderboardModel.preload_graph(:down))
    |> Enum.each(&update_pages(&1, from_pid))

    :ok
  end

  # A condition of the license check changed for `user`: their open
  # leaderboard pages run it again (UC-LINK-03 A2).
  @impl true
  def intercept({:license, :check_changed}, %{user: %{id: user_id} = user, from_pid: from_pid}) do
    user
    |> Systems.Project.Public.list_owned_items(
      :leaderboard,
      Graphite.LeaderboardModel.preload_graph(:down)
    )
    |> Enum.each(fn %{id: id} = leaderboard ->
      dispatch!({:page, Graphite.LeaderboardContentPage}, %{
        id: id,
        user_id: user_id,
        model: leaderboard,
        from_pid: from_pid
      })
    end)

    :ok
  end

  defp update_pages(%Graphite.LeaderboardModel{} = leaderboard, from_pid) do
    [
      Graphite.LeaderboardPage,
      Graphite.LeaderboardContentPage
    ]
    |> Enum.each(&update_page(&1, leaderboard, from_pid))
  end

  defp update_page(page, model, from_pid) do
    dispatch!({:page, page}, %{id: model.id, model: model, from_pid: from_pid})
  end

  defp update_tool_view(tool, from_pid) do
    dispatch!({:embedded_live_view, Graphite.ToolView}, %{
      id: tool.id,
      model: tool,
      from_pid: from_pid
    })
  end
end
