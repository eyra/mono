defmodule Systems.Email.TaskStrategy do
  @moduledoc """
  Sends an email in the background, like `Bamboo.TaskSupervisorStrategy`.

  A sign-in email (`:sign_in_mail` in its `private`, set by
  `Systems.Account.UserNotifier`) that can't be sent writes one error line,
  `Sign-in email delivery error: kind=<kind> reason=<reason>`, so the failure
  can be alerted on. The reason is the transport error, such as `:timeout`, or
  else the error's module, never its message: the message of a
  `Bamboo.ApiError` holds every parameter sent to the provider, the recipient
  and the body included. A delivery that exits gives its reason only when it is
  an atom, else `exit`. Other emails fail as with Bamboo's strategy.
  """
  @behaviour Bamboo.DeliverLaterStrategy

  require Logger

  @impl true
  def deliver_later(adapter, email, config) do
    Task.Supervisor.start_child(Bamboo.TaskSupervisorStrategy.supervisor_name(), fn ->
      deliver(adapter, email, config)
    end)
  end

  defp deliver(adapter, %{private: %{sign_in_mail: kind}} = email, config) do
    case adapter.deliver(email, config) do
      {:error, error} -> log_error(kind, reason(error))
      _ -> :ok
    end
  rescue
    error -> log_error(kind, reason(error))
  catch
    :exit, exit_reason -> log_error(kind, exit_reason(exit_reason))
  end

  defp deliver(adapter, email, config) do
    case adapter.deliver(email, config) do
      {:error, error} -> raise error
      _ -> :ok
    end
  end

  defp log_error(kind, reason) do
    Logger.error("Sign-in email delivery error: kind=#{kind} reason=#{reason}")
  end

  # A transport error comes as the inspected atom, such as ":timeout".
  defp reason(%Bamboo.ApiError{message: message} = error) do
    if message =~ ~r/\A:\w+\z/, do: message, else: inspect(error.__struct__)
  end

  defp reason(%module{}), do: inspect(module)
  defp reason(_error), do: "unknown"

  # Any other exit reason can quote the request, recipient and body included.
  defp exit_reason(exit_reason) when is_atom(exit_reason), do: inspect(exit_reason)
  defp exit_reason(_exit_reason), do: "exit"
end
