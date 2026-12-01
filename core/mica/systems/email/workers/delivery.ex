defmodule Systems.Email.Delivery do
  @moduledoc """
  Sends one queued notification email.

  A failed delivery fails the job, so Oban retries it. Five attempts, waiting
  1, 4, 10 and 15 minutes in between, put the last try about 30 minutes after
  the first: long enough to ride out an outage at the mail provider, short
  enough that the mail doesn't arrive days late. After the last try the job
  is discarded.

  The reason a delivery failed is logged and kept on the job without the
  recipient or the content of the email.
  """
  use Oban.Worker, queue: :email_delivery, max_attempts: 5
  require Logger

  alias Systems.{
    Email
  }

  @waits_in_minutes [1, 4, 10, 15]

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    case deliver(args) do
      {:error, error} ->
        reason = reason(error)
        Logger.error("Email delivery error: #{reason}")
        {:error, reason}

      _ ->
        Logger.debug("Email delivery succeeded")
        :ok
    end
  end

  # A job queued with more attempts waits the longest time after the rest.
  @impl Oban.Worker
  def backoff(%Oban.Job{attempt: attempt}) do
    minutes = Enum.at(@waits_in_minutes, attempt - 1, List.last(@waits_in_minutes))
    minutes * 60
  end

  defp deliver(
         %{
           "to" => to,
           "from" => from,
           "title" => title,
           "byline" => byline,
           "message" => message
         } = args
       ) do
    deliver(%Email.Model{
      to: to,
      from: from,
      subject: Map.get(args, "subject"),
      title: title,
      byline: byline,
      message: message,
      html_message: Map.get(args, "html_message")
    })
  end

  defp deliver(%Email.Model{} = email) do
    Email.Public.deliver_now(email)
  end

  # Bamboo's errors carry the email: a Mailgun error lists every parameter it
  # sent (address, subject, body), an SES error quotes AWS's answer, and
  # Bamboo's own errors hold the whole email.
  defp reason(error) when is_binary(error), do: error
  defp reason(%Bamboo.ApiError{message: message}), do: "Bamboo.ApiError: #{api_error(message)}"
  defp reason(%module{} = error) when is_exception(error), do: inspect(module)

  defp api_error(message) do
    cond do
      service =
          capture(~r/\AThere was a problem sending the email through the (\w+) API\./, message) ->
        "#{service} answered with an error"

      status = capture(~r/\A\{:http_error, (\d+),/, message) ->
        "HTTP #{status}"

      aws_error_type = capture(~r/\A\{"(\w+)", /, message) ->
        aws_error_type

      transport_error = capture(~r/\A(?:%\{reason: )?(:\w+)\}?\z/, message) ->
        transport_error

      true ->
        "unknown"
    end
  end

  defp capture(regex, message) do
    case Regex.run(regex, message, capture: :all_but_first) do
      [value] -> value
      nil -> nil
    end
  end
end
