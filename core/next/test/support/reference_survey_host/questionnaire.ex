defmodule Next.ReferenceSurveyHost.Questionnaire do
  @moduledoc """
  The launch URL (contract §3) and a questionnaire of two questions.

  A verified launch goes, in this order:

  - to `unavailable` (`reason` `closed`) for a questionnaire the host was started with
    as closed;
  - to `completed` for a member who already finished this questionnaire here;
  - otherwise to the questionnaire, at the host's own URL without the launch token.

  The participant then submits the questionnaire (`completed`), stops for now
  (`incomplete`) or is screened out (`unavailable`, `reason` `screenout`). Each result goes
  to Next's webhook first and then back with the participant.
  """

  alias Next.ReferenceSurveyHost
  alias Next.ReferenceSurveyHost.JWT
  alias Next.ReferenceSurveyHost.Launch
  alias Next.ReferenceSurveyHost.Page
  alias Next.ReferenceSurveyHost.Result

  @session_lifetime 2 * 60 * 60
  @cookie "questionnaire_session"
  @finished_lifetime 365 * 24 * 60 * 60

  @answers %{
    "complete" => {"completed", nil},
    "stop" => {"incomplete", nil},
    "screenout" => {"unavailable", "screenout"}
  }

  def launch(%{query_params: params} = conn, %ReferenceSurveyHost{} = host) do
    case Launch.verify(host, params["launch_token"]) do
      {:ok, launch} -> start(conn, host, launch)
      # An unverified token's return_url can't be trusted: no redirect
      {:error, reason} -> Page.error(conn, 400, "This launch is not valid (#{reason}).")
    end
  end

  defp start(
         conn,
         %ReferenceSurveyHost{closed: closed} = host,
         %{"questionnaire_id" => questionnaire_id} = launch
       ) do
    cond do
      questionnaire_id in closed -> finish(conn, host, launch, "unavailable", "closed")
      finished?(host, launch) -> finish(conn, host, launch, "completed", nil)
      true -> open(conn, host, launch)
    end
  end

  # Takes the launch token out of the address bar. The questionnaire's URL alone isn't
  # enough to answer it: the browser that launched gets a secret in an HttpOnly, SameSite
  # cookie for that URL, and only with it can the questionnaire be seen and answered.
  defp open(conn, host, launch) do
    id = JWT.random_id()
    secret = JWT.random_id()
    expires_at = System.os_time(:second) + @session_lifetime
    :ok = ReferenceSurveyHost.put(host, {:session, id}, {secret, launch}, expires_at)

    conn
    |> Plug.Conn.put_resp_cookie(@cookie, secret,
      path: "/questionnaire/#{id}",
      http_only: true,
      same_site: "Lax",
      secure: String.starts_with?(host.url, "https://"),
      max_age: @session_lifetime
    )
    |> Page.redirect("/questionnaire/#{id}")
  end

  def show(conn, host, id) do
    case session(conn, host, id) do
      {:ok, %{"questionnaire_id" => questionnaire_id}} ->
        Page.html(conn, 200, "Questionnaire #{questionnaire_id}", form(id))

      {:error, reason} ->
        session_error(conn, reason)
    end
  end

  def answer(%{body_params: %{"action" => action}} = conn, host, id)
      when is_map_key(@answers, action) do
    {status, reason} = Map.fetch!(@answers, action)

    with {:ok, _launch} <- session(conn, host, id),
         {:ok, {_secret, launch}} <- ReferenceSurveyHost.take(host, {:session, id}) do
      finish(conn, host, launch, status, reason)
    else
      {:error, reason} -> session_error(conn, reason)
    end
  end

  def answer(conn, _host, _id), do: Page.error(conn, 400, "Unknown answer.")

  # The launch of a session, for the browser that holds its cookie
  defp session(conn, host, id) do
    with {:ok, {secret, launch}} <- ReferenceSurveyHost.fetch(host, {:session, id}),
         %{@cookie => given} <- Plug.Conn.fetch_cookies(conn).cookies,
         true <- Plug.Crypto.secure_compare(given, secret) do
      {:ok, launch}
    else
      {:error, :not_found} -> {:error, :not_found}
      _ -> {:error, :other_browser}
    end
  end

  defp session_error(conn, :not_found),
    do: Page.error(conn, 404, "This questionnaire session has ended.")

  defp session_error(conn, :other_browser),
    do: Page.error(conn, 403, "Open this questionnaire in the browser that started it.")

  defp finish(conn, host, launch, status, reason) do
    if status == "completed", do: mark_finished(host, launch)
    Result.send_webhook(host, launch, status, reason)
    Page.redirect(conn, Result.return_url(host, launch, status, reason))
  end

  defp finished?(host, %{"sub" => sub, "questionnaire_id" => questionnaire_id}),
    do: match?({:ok, _}, ReferenceSurveyHost.fetch(host, {:finished, sub, questionnaire_id}))

  defp mark_finished(host, %{"sub" => sub, "questionnaire_id" => questionnaire_id}) do
    expires_at = System.os_time(:second) + @finished_lifetime
    ReferenceSurveyHost.put(host, {:finished, sub, questionnaire_id}, true, expires_at)
  end

  defp form(id) do
    """
    <form method="post" action="/questionnaire/#{Page.escape(id)}" data-testid="host-questionnaire">
      <fieldset>
        <legend>How often do you read a newspaper?</legend>
        <label><input type="radio" name="newspaper" value="daily"> Daily</label>
        <label><input type="radio" name="newspaper" value="weekly"> Weekly</label>
        <label><input type="radio" name="newspaper" value="never"> Never</label>
      </fieldset>
      <fieldset>
        <legend>How many people live in your household?</legend>
        <input type="number" name="household" min="1">
      </fieldset>
      <p>
        <button name="action" value="complete" data-testid="host-complete">Submit</button>
        <button name="action" value="stop" data-testid="host-stop">Stop for now</button>
        <button name="action" value="screenout" data-testid="host-screenout">Screen me out</button>
      </p>
    </form>
    """
  end
end
