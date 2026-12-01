defmodule Systems.Email.Delivery do
  @moduledoc """
  Sends one queued notification email.

  A failed delivery fails the job, so Oban retries it. Five attempts with
  Oban's default backoff put the last try about ten minutes after the first:
  long enough to ride out a short outage at the mail provider, short enough
  that the mail doesn't arrive days late. After the last try the job is
  discarded.
  """
  use Oban.Worker, queue: :email_delivery, max_attempts: 5
  require Logger

  alias Systems.{
    Email
  }

  @impl Oban.Worker
  def perform(%Oban.Job{args: args}) do
    case deliver(args) do
      {:error, error} ->
        Logger.error("Email delivery error: #{message(error)}")
        {:error, error}

      _ ->
        Logger.debug("Email delivery succeeded")
        :ok
    end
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

  # Bamboo's adapters fail with an exception struct, which string
  # interpolation can't render.
  defp message(error) when is_exception(error), do: Exception.message(error)
  defp message(error) when is_binary(error), do: error
  defp message(error), do: inspect(error)
end
