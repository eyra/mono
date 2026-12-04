defmodule Next.ReferenceSurveyHost.Result do
  @moduledoc """
  Result tokens (contract §4.1) and their delivery: by the webhook (§4.4) and by the
  participant's return (§4.3). Every delivery gets a token of its own, with a new `jti`.
  """

  require Logger

  alias Next.ReferenceSurveyHost
  alias Next.ReferenceSurveyHost.JWT

  @typ "questionnaire-result+jwt"
  @lifetime 5 * 60
  @longest_retry_ms 60 * 60 * 1_000

  @doc """
  Sends the result to Next's webhook, and keeps retrying in the background with backoff
  while Next doesn't answer `204`. Returns once the first attempt is done.
  """
  def send_webhook(%ReferenceSurveyHost{} = host, launch, status, reason) do
    case post(host, launch, status, reason) do
      :ok -> :ok
      :error -> retry(host, launch, status, reason)
    end
  end

  defp retry(%ReferenceSurveyHost{retry_for: retry_for}, _launch, _status, _reason)
       when retry_for <= 0,
       do: :error

  defp retry(host, launch, status, reason) do
    deadline = System.os_time(:second) + host.retry_for
    first = host.first_retry_ms
    Task.start(fn -> retry_loop(host, launch, status, reason, first, deadline) end)
    :error
  end

  defp retry_loop(host, launch, status, reason, delay, deadline) do
    Process.sleep(delay)

    with :error <- post(host, launch, status, reason),
         true <- System.os_time(:second) < deadline do
      retry_loop(host, launch, status, reason, min(delay * 2, @longest_retry_ms), deadline)
    end
  end

  defp post(%ReferenceSurveyHost{webhook_url: url} = host, launch, status, reason) do
    request =
      {String.to_charlist(url), [], ~c"application/jwt", token(host, launch, status, reason)}

    response =
      case :httpc.request(:post, request, [timeout: 10_000], body_format: :binary) do
        {:ok, {{_, code, _}, _headers, _body}} -> code
        {:error, error} -> error
      end

    ReferenceSurveyHost.record_delivery(host, %{
      status: status,
      reason: reason,
      response: response
    })

    if response == 204 do
      :ok
    else
      Logger.warning("[ReferenceSurveyHost] webhook answered #{inspect(response)}")
      :error
    end
  end

  @doc "`return_url` with a new result token as the query parameter `result`."
  def return_url(
        %ReferenceSurveyHost{} = host,
        %{"return_url" => return_url} = launch,
        status,
        reason
      ) do
    query = URI.encode_query(%{"result" => token(host, launch, status, reason)})
    return_url |> URI.parse() |> URI.append_query(query) |> URI.to_string()
  end

  @doc "A new result token for `launch`, the claims of the launch token."
  def token(
        %ReferenceSurveyHost{url: issuer, next_issuer: next_issuer, key: key},
        launch,
        status,
        reason
      )
      when status in ["completed", "incomplete", "unavailable"] do
    %{"sub" => sub, "questionnaire_id" => questionnaire_id, "jti" => launch_id} = launch
    now = System.os_time(:second)

    claims =
      %{
        "iss" => issuer,
        "aud" => next_issuer,
        "sub" => sub,
        "questionnaire_id" => questionnaire_id,
        "launch" => launch_id,
        "status" => status,
        "jti" => JWT.random_id(),
        "iat" => now,
        "exp" => now + @lifetime
      }
      |> put_reason(reason)

    JWT.sign(key, claims, @typ)
  end

  defp put_reason(claims, nil), do: claims
  defp put_reason(claims, reason), do: Map.put(claims, "reason", reason)
end
