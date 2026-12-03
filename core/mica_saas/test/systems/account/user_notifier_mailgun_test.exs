defmodule MicaSaas.Systems.Account.UserNotifierMailgunTest do
  # Sends through Mailgun as deployed (`Mica.RuntimeConfig.mailer/2`), against
  # a local Mailgun. The mailer config is global, so not async.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Mica.Factories
  alias Systems.Account.UserNotifier
  alias Systems.Email

  @address "participant.private@example.org"
  @code "482913"

  setup do
    bypass = Bypass.open()
    original = Application.get_env(:mica, Email.Mailer)

    Application.put_env(
      :mica,
      Email.Mailer,
      Mica.RuntimeConfig.mailer(%{"MAILGUN_API_KEY" => "key-test"},
        name: "Next",
        domain: "example.org",
        mail_domain: "mail.example.org",
        mailgun_base_uri: "http://localhost:#{bypass.port}"
      )
    )

    on_exit(fn -> Application.put_env(:mica, Email.Mailer, original) end)
    {:ok, bypass: bypass}
  end

  test "a sign-in code Mailgun refuses writes one error line", %{bypass: bypass} do
    mailgun_responds(bypass, 400, ~s({"message": "'to' parameter is not a valid address"}))

    log = capture_log(fn -> deliver_otp() end)

    assert count(log, "Sign-in email delivery error") == 1
    assert log =~ "[error] Sign-in email delivery error: kind=otp_sign_in reason=Bamboo.ApiError"
  end

  test "a sign-in code Mailgun refuses leaves the address out of the log", %{bypass: bypass} do
    mailgun_responds(bypass, 400, ~s({"message": "'to' parameter is not a valid address"}))

    log = capture_log(fn -> deliver_otp() end)

    refute log =~ @address
  end

  test "a sign-in code Mailgun refuses leaves the code out of the log", %{bypass: bypass} do
    mailgun_responds(bypass, 400, ~s({"message": "'to' parameter is not a valid address"}))

    log = capture_log(fn -> deliver_otp() end)

    refute log =~ @code
  end

  test "a password reset Mailgun refuses leaves the link out of the log", %{bypass: bypass} do
    mailgun_responds(bypass, 400, ~s({"message": "'to' parameter is not a valid address"}))
    user = Factories.build(:member, %{email: @address})
    url = "https://example.org/user/reset-password/SECRETRESETTOKEN"

    log =
      capture_log(fn ->
        {:ok, _} = UserNotifier.deliver_reset_password_instructions(user, url)
        await_deliveries()
      end)

    assert log =~ "Sign-in email delivery error: kind=reset_password_instructions"
    refute log =~ "SECRETRESETTOKEN"
  end

  test "an account confirmation Mailgun refuses writes its line without address or link",
       %{bypass: bypass} do
    mailgun_responds(bypass, 400, ~s({"message": "'to' parameter is not a valid address"}))
    user = Factories.build(:member, %{email: @address})
    url = "https://example.org/user/activate/SECRETCONFIRMTOKEN"

    log =
      capture_log(fn ->
        {:ok, _} = UserNotifier.deliver_confirmation_instructions(user, url)
        await_deliveries()
      end)

    assert log =~
             "[error] Sign-in email delivery error: kind=account_confirmation_instructions reason=Bamboo.ApiError"

    refute log =~ @address
    refute log =~ "SECRETCONFIRMTOKEN"
  end

  test "an already-activated notice Mailgun refuses writes its line without address or link",
       %{bypass: bypass} do
    mailgun_responds(bypass, 400, ~s({"message": "'to' parameter is not a valid address"}))
    user = Factories.build(:member, %{email: @address})
    url = "https://example.org/user/signin/SECRETSIGNINLINK"

    log =
      capture_log(fn ->
        {:ok, _} = UserNotifier.deliver_already_activated_notification(user, url)
        await_deliveries()
      end)

    assert log =~
             "[error] Sign-in email delivery error: kind=already_activated_notification reason=Bamboo.ApiError"

    refute log =~ @address
    refute log =~ "SECRETSIGNINLINK"
  end

  test "a welcome email Mailgun refuses writes its line without address", %{bypass: bypass} do
    mailgun_responds(bypass, 400, ~s({"message": "'to' parameter is not a valid address"}))
    user = Factories.build(:member, %{email: @address})

    log =
      capture_log(fn ->
        {:ok, _} = UserNotifier.deliver_account_created(user)
        await_deliveries()
      end)

    assert log =~
             "[error] Sign-in email delivery error: kind=account_created reason=Bamboo.ApiError"

    refute log =~ @address
  end

  test "a sign-in code Mailgun can't be reached for writes the transport error",
       %{bypass: bypass} do
    Bypass.down(bypass)

    log = capture_log(fn -> deliver_otp() end)

    assert log =~
             "[error] Sign-in email delivery error: kind=otp_sign_in reason=:econnrefused"
  end

  test "a sent sign-in code writes no error line", %{bypass: bypass} do
    mailgun_responds(bypass, 200, ~s({"id": "<1@mail.example.org>", "message": "Queued"}))

    log = capture_log(fn -> deliver_otp() end)

    assert count(log, "Sign-in email delivery error") == 0
  end

  defp deliver_otp do
    {:ok, _} = UserNotifier.deliver_otp(@address, @code)
    await_deliveries()
  end

  defp mailgun_responds(bypass, status, body) do
    Bypass.expect_once(bypass, "POST", "/mail.example.org/messages", fn conn ->
      Plug.Conn.resp(conn, status, body)
    end)
  end

  defp await_deliveries do
    Bamboo.TaskSupervisorStrategy.supervisor_name()
    |> Task.Supervisor.children()
    |> Enum.map(&Process.monitor/1)
    |> Enum.each(fn ref -> assert_receive {:DOWN, ^ref, :process, _, _}, 5_000 end)
  end

  defp count(log, text), do: length(String.split(log, text)) - 1
end
