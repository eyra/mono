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

  alias Systems.Alliance
  alias Systems.Assignment
  alias Systems.Crew

  @doc "The return: records the result, then redirects to the assignment without the token."
  def return(conn, %{"result" => token}) when is_binary(token) do
    case Alliance.Public.record_result(token, issuer()) do
      {:ok, %{task: %Crew.TaskModel{crew_id: crew_id}}} ->
        %Assignment.Model{id: id} = Assignment.Public.get_by(%Crew.Model{id: crew_id})
        redirect(conn, to: ~m"/assignment/#{id}")

      {:error, reason} ->
        Logger.warning("[Alliance] refused a returned result: #{reason}")
        refuse(conn)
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

  defp refuse(conn) do
    conn
    |> put_status(400)
    |> put_view(html: MicaWeb.ErrorHTML)
    |> render(:"400")
  end

  defp issuer, do: Mica.SaaS.endpoint().url()
end
