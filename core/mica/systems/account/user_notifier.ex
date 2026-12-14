defmodule Systems.Account.UserNotifier do
  alias Systems.{
    Email
  }

  # `Systems.Email.TaskStrategy` logs a failed sign-in email by its kind.
  defp deliver_later(email, kind) do
    email
    |> Bamboo.Email.put_private(:sign_in_mail, kind)
    |> Email.Public.deliver_later()
  end

  @doc """
  Deliver OTP sign-in code to the given email address.
  """
  def deliver_otp(email, code) do
    Email.Factory.otp_sign_in(email, code)
    |> deliver_later(:otp_sign_in)
  end

  @doc """
  Deliver instructions to confirm account.
  """
  def deliver_confirmation_instructions(user, url) do
    Email.Factory.account_confirmation_instructions(user, url)
    |> deliver_later(:account_confirmation_instructions)
  end

  @doc """
  Deliver instructions to reset a user password.
  """
  def deliver_reset_password_instructions(user, url) do
    Email.Factory.reset_password_instructions(user, url)
    |> deliver_later(:reset_password_instructions)
  end

  @doc """
  Deliver instructions to users that are already activated.
  """
  def deliver_already_activated_notification(user, url) do
    Email.Factory.already_activated_notification(user, url)
    |> deliver_later(:already_activated_notification)
  end

  @doc """
  Deliver the welcome email to a new account.
  """
  def deliver_account_created(user) do
    Email.Factory.account_created(user)
    |> deliver_later(:account_created)
  end

  @doc """
  Confirm to a deleted account's former address that the account is deleted.
  """
  def deliver_account_deleted(user) do
    Email.Factory.account_deleted(user)
    |> deliver_later(:account_deleted)
  end
end
