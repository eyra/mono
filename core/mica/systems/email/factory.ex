defmodule Systems.Email.Factory do
  use Bamboo.Phoenix, template: Systems.Email.EmailHTML

  alias Systems.{
    Email
  }

  def mail_user(emails) when is_list(emails) do
    Email.Public.base_email() |> to(emails)
  end

  def mail_user(email) when is_binary(email) do
    Email.Public.base_email() |> to(email)
  end

  def mail_user(%{email: email} = user) do
    mail_user(email) |> assign(:user, user)
  end

  def otp_sign_in(email, code) when is_binary(email) do
    mail_user(email)
    |> subject("Your sign-in code")
    |> render(:otp_sign_in, code: code)
  end

  def account_confirmation_instructions(user, url) do
    mail_user(user)
    |> subject("Activate your account")
    |> render(:account_confirmation_instructions, url: url)
  end

  def reset_password_instructions(user, url) do
    mail_user(user)
    |> subject("Password reset")
    |> render(:reset_password_instructions, url: url)
  end

  def already_activated_notification(user, url) do
    mail_user(user)
    |> subject("Already activated")
    |> render(:already_activated_notification, url: url)
  end

  def account_created(user) do
    mail_user(user)
    |> assign(:email_header_image, "notification")
    |> subject("Welcome")
    |> render(:account_created)
  end

  def account_deleted(user) do
    mail_user(user)
    |> assign(:email_header_image, "notification")
    |> subject("Your account is deleted")
    |> render(:account_deleted)
  end

  def debug(subject, message, from_user, to_user) do
    mail_user(to_user)
    |> from(from_user.email)
    |> subject(subject)
    |> render(:debug_message, body: message, from_user: from_user, to_user: to_user)
  end

  def contribution_accepted(user, metadata) do
    mail_user(user)
    |> subject("Your contribution was accepted")
    |> render(:contribution_accepted, metadata: metadata)
  end

  def contribution_declined(user, metadata) do
    mail_user(user)
    |> subject("Your contribution was declined")
    |> render(:contribution_declined, metadata: metadata)
  end

  @doc """
  A notification with `title`, `byline` and the plain-text `message`.
  Options: `subject` (default "Next notification") and `html_message`, the
  HTML part (default: `message` as paragraphs).
  """
  def notification(title, byline, message, to, opts \\ []) do
    text_message = message
    html_message = Keyword.get(opts, :html_message) || to_html(message)

    mail_user(to)
    |> subject(Keyword.get(opts, :subject) || "Next notification")
    |> render(:notification,
      title: title,
      byline: byline,
      text_message: text_message,
      html_message: html_message
    )
  end

  defp to_html(message) do
    message
    |> String.split("\n\n")
    |> Enum.map(&String.trim(&1))
    |> Enum.map(&String.replace(&1, "\n", "<br>"))
    |> Enum.filter(&(byte_size(&1) != 0))
    |> Enum.map_join(&"<p>#{&1}</p>")
  end
end
