defmodule Systems.Assignment.PanelInfo do
  @moduledoc """
  What the link a participant entered an assignment through tells about them there: the
  panel (`:affiliate` or `:next`), the end-of-workflow URL (`redirect_url`) and the
  participant id from the link.

  The session keeps it per assignment, so another assignment opened in the same session
  doesn't get it: not the end-of-workflow URL, so not the done button that needs it, and
  not the participant id. The session is a cookie of at most 4 KB, so it keeps the info
  of the five assignments entered last; an older one gets it again through its link.
  """

  import Plug.Conn, only: [get_session: 1, get_session: 2, put_session: 3]

  @session_key "panel_info"
  @max_assignments 5

  @doc """
  Puts `info` in the session for the assignment with `assignment_id`, as the info of the
  assignment entered last.
  """
  def put(%Plug.Conn{} = conn, assignment_id, %{} = info) when is_integer(assignment_id) do
    infos =
      conn
      |> get_session(@session_key)
      |> infos()
      |> List.keydelete(assignment_id, 0)

    put_session(conn, @session_key, Enum.take([{assignment_id, info} | infos], @max_assignments))
  end

  @doc """
  The info for the assignment with `assignment_id`, from a conn or a LiveView session;
  `nil` when the session has none for it.
  """
  def get(%Plug.Conn{} = conn, assignment_id) when is_integer(assignment_id) do
    get(get_session(conn), assignment_id)
  end

  def get(%{} = session, assignment_id) when is_integer(assignment_id) do
    case session |> Map.get(@session_key) |> infos() |> List.keyfind(assignment_id, 0) do
      {_, info} -> info
      nil -> nil
    end
  end

  def get(nil, _assignment_id), do: nil

  # A session from before it kept the info per assignment has one map, for no
  # assignment in particular
  defp infos(infos) when is_list(infos), do: infos
  defp infos(_), do: []
end
