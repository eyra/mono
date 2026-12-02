defmodule Systems.Email.TaskStrategy do
  @moduledoc """
  Sends an email in the background, like `Bamboo.TaskSupervisorStrategy`.

  An email that can't be sent writes one error line instead of crashing the
  task:

    * a sign-in email (`:sign_in_mail` in its `private`, set by
      `Systems.Account.UserNotifier`):
      `Sign-in email delivery error: kind=<kind> reason=<reason>`, which an
      alert matches;
    * any other email:
      `Background email delivery error: template=<template> reason=<reason>`,
      where the template is the one `Bamboo.Phoenix` rendered, such as
      `contribution_declined`, or `unknown`.

  The reason (`reason/1`) is the transport error, such as `:timeout`, or else
  the error's module, never its message: the message of a `Bamboo.ApiError`
  holds every parameter sent to the provider, the recipient and the body
  included. A delivery that exits gives its reason only when it is an atom,
  else `exit`.
  """
  @behaviour Bamboo.DeliverLaterStrategy

  require Logger

  @impl true
  def deliver_later(adapter, email, config) do
    Task.Supervisor.start_child(Bamboo.TaskSupervisorStrategy.supervisor_name(), fn ->
      deliver(adapter, email, config)
    end)
  end

  defp deliver(adapter, email, config) do
    case adapter.deliver(email, config) do
      {:error, error} -> log_error(email, reason(error))
      _ -> :ok
    end
  rescue
    error -> log_error(email, reason(error))
  catch
    :exit, exit_reason -> log_error(email, exit_reason(exit_reason))
  end

  defp log_error(%{private: %{sign_in_mail: kind}}, reason) do
    Logger.error("Sign-in email delivery error: kind=#{kind} reason=#{reason}")
  end

  defp log_error(email, reason) do
    Logger.error("Background email delivery error: template=#{template(email)} reason=#{reason}")
  end

  defp template(%{private: %{view_template: template}}) when is_atom(template), do: template
  defp template(_email), do: "unknown"

  @doc """
  Why a delivery failed, without the email: the transport error, such as
  `:timeout`, else the error's module, such as `Bamboo.ApiError`, else
  `unknown`.
  """
  # A transport error comes as the inspected atom, such as ":timeout".
  def reason(%Bamboo.ApiError{message: message} = error) do
    if message =~ ~r/\A:\w+\z/, do: message, else: inspect(error.__struct__)
  end

  def reason(%module{}), do: inspect(module)
  def reason(_error), do: "unknown"

  # Any other exit reason can quote the request, recipient and body included.
  defp exit_reason(exit_reason) when is_atom(exit_reason), do: inspect(exit_reason)
  defp exit_reason(_exit_reason), do: "exit"
end
