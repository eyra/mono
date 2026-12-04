defmodule Systems.Alliance.ResultController do
  @moduledoc """
  Takes an Alliance's signed result (contract §4): `return/2` when the Alliance sends the
  participant back with it, `create/2` when it posts it to the webhook. Both record it
  with `Alliance.Public.record_result/2`, once per launch and status.
  """
  use MicaWeb,
      {:controller,
       [formats: [:html, :json], layouts: [html: MicaWeb.Layouts], namespace: MicaWeb]}

  require Logger

  alias Systems.Account
  alias Systems.Alliance
  alias Systems.Assignment
  alias Systems.Crew

  @doc """
  The return: records the result, then redirects to the assignment, so the token leaves
  the address bar. A refused result redirects to this route without it and shows the
  error there: the token names the member's `sub`, and shouldn't stay in the browser's
  history either.
  """
  def return(conn, %{"result" => token}) when is_binary(token) do
    case Alliance.Public.record_result(token, issuer()) do
      {:ok, %{task: %Crew.TaskModel{crew_id: crew_id}}} ->
        redirect(conn, to: after_return(conn, Assignment.Public.get_by(%Crew.Model{id: crew_id})))

      {:error, reason} ->
        Logger.warning("[Alliance] refused a returned result: #{reason}")
        redirect(conn, to: ~m"/alliance/return")
    end
  end

  def return(conn, _params), do: refuse(conn)

  @doc "The webhook: the body is the result token (`application/jwt`); 204 once recorded."
  def create(conn, _params) do
    with {:ok, token, conn} <- read_body(conn),
         {:ok, _result} <- Alliance.Public.record_result(String.trim(token), issuer()) do
      send_resp(conn, 204, "")
    else
      {:error, reason} when is_atom(reason) ->
        Logger.warning("[Alliance] refused a result posted to the webhook: #{reason}")
        send_resp(conn, 400, "")

      _ ->
        send_resp(conn, 400, "")
    end
  end

  # The task's assignment; the start page for a task whose crew has none any more
  defp after_return(_conn, %Assignment.Model{id: id}), do: ~m"/assignment/#{id}"

  defp after_return(conn, nil),
    do: Account.Public.start_page_path(conn.assigns[:current_user])

  defp refuse(conn) do
    conn
    |> put_status(400)
    |> put_view(html: MicaWeb.ErrorHTML)
    |> render(:"400")
  end

  defp issuer, do: Mica.SaaS.endpoint().url()
end
