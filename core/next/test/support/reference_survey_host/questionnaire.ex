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

  # Takes the launch token out of the address bar
  defp open(conn, host, launch) do
    id = JWT.random_id()

    :ok =
      ReferenceSurveyHost.put(
        host,
        {:session, id},
        launch,
        System.os_time(:second) + @session_lifetime
      )

    Page.redirect(conn, "/questionnaire/#{id}")
  end

  def show(conn, host, id) do
    case ReferenceSurveyHost.fetch(host, {:session, id}) do
      {:ok, %{"questionnaire_id" => questionnaire_id}} ->
        Page.html(conn, 200, "Questionnaire #{questionnaire_id}", form(id))

      {:error, :not_found} ->
        Page.error(conn, 404, "This questionnaire session has ended.")
    end
  end

  def answer(%{body_params: %{"action" => action}} = conn, host, id)
      when is_map_key(@answers, action) do
    {status, reason} = Map.fetch!(@answers, action)

    case ReferenceSurveyHost.take(host, {:session, id}) do
      {:ok, launch} -> finish(conn, host, launch, status, reason)
      {:error, :not_found} -> Page.error(conn, 404, "This questionnaire session has ended.")
    end
  end

  def answer(conn, _host, _id), do: Page.error(conn, 400, "Unknown answer.")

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
