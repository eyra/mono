defmodule Systems.Email.TaskStrategy do
  @moduledoc """
  Sends an email in the background, like `Bamboo.TaskSupervisorStrategy`.

  A sign-in email (`:sign_in_mail` in its `private`, set by
  `Systems.Account.UserNotifier`) that can't be sent writes one error line,
  `Sign-in email delivery error: kind=<kind> reason=<reason>`, so the failure
  can be alerted on. The reason is the transport error, such as `:timeout`, or
  else the error's module, never its message: the message of a
  `Bamboo.ApiError` holds every parameter sent to the provider, the recipient
  and the body included. Other emails fail as with Bamboo's strategy.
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
      {:error, error} -> log_error(kind, error)
      _ -> :ok
    end
  rescue
    error -> log_error(kind, error)
  end

  defp deliver(adapter, email, config) do
    case adapter.deliver(email, config) do
      {:error, error} -> raise error
      _ -> :ok
    end
  end

  defp log_error(kind, error) do
    Logger.error("Sign-in email delivery error: kind=#{kind} reason=#{reason(error)}")
  end

  # A transport error comes as the inspected atom, such as ":timeout".
  defp reason(%Bamboo.ApiError{message: message} = error) do
    if message =~ ~r/\A:\w+\z/, do: message, else: inspect(error.__struct__)
  end

  defp reason(%module{}), do: inspect(module)
  defp reason(_error), do: "unknown"
end
