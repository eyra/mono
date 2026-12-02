defmodule Systems.Email.TaskStrategyTest do
  # The log is captured from every process, so not async.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  alias Systems.Email.TaskStrategy

  @address "participant.private@example.org"
  @code "482913"

  defmodule ExitingAdapter do
    @moduledoc false
    @behaviour Bamboo.Adapter

    # Exits like a hackney connection that stops during the request, with the
    # request in the reason.
    @impl true
    def deliver(%{private: %{exit_reason: :request}}, _config) do
      request =
        {:request, "POST", "/messages", [], "to=participant.private@example.org&text=482913"}

      exit({:some_crash, {:gen_statem, :call, [self(), request, :infinity]}})
    end

    def deliver(%{private: %{exit_reason: exit_reason}}, _config), do: exit(exit_reason)

    @impl true
    def handle_config(config), do: config

    @impl true
    def supports_attachments?, do: false
  end

  test "a sign-in email whose delivery exits writes the error line" do
    log = capture_log(fn -> deliver(sign_in_email(:request)) end)

    assert log =~ "[error] Sign-in email delivery error: kind=otp_sign_in reason=exit"
  end

  test "a sign-in email whose delivery exits leaves the request out of the log" do
    log = capture_log(fn -> deliver(sign_in_email(:request)) end)

    refute log =~ @address
    refute log =~ @code
  end

  test "a sign-in email whose delivery exits with an atom writes that atom" do
    log = capture_log(fn -> deliver(sign_in_email(:noproc)) end)

    assert log =~ "[error] Sign-in email delivery error: kind=otp_sign_in reason=:noproc"
  end

  test "another email whose delivery exits writes the background line, not the sign-in line" do
    log = capture_log(fn -> deliver(other_email(:noproc)) end)

    assert log =~ "[error] Background email delivery error: template=unknown reason=:noproc"
    refute log =~ "Sign-in email delivery error"
  end

  test "another email whose delivery exits leaves the request out of the log" do
    log = capture_log(fn -> deliver(other_email(:request)) end)

    assert log =~ "[error] Background email delivery error: template=unknown reason=exit"
    refute log =~ @address
    refute log =~ @code
  end

  describe "a sign-in email that Mailgun refuses" do
    setup do
      bypass = Bypass.open()

      Bypass.expect_once(bypass, "POST", "/mail.example.org/messages", fn conn ->
        Plug.Conn.resp(conn, 400, ~s({"message": "Domain is not allowed to send"}))
      end)

      config = %{
        api_key: "test-key",
        domain: "mail.example.org",
        base_uri: "http://localhost:#{bypass.port}"
      }

      email =
        Bamboo.Email.new_email(
          to: @address,
          from: "no-reply@mail.example.org",
          subject: "Your sign-in code",
          text_body: "Your code is #{@code}"
        )
        |> Bamboo.Email.put_private(:sign_in_mail, :otp_sign_in)
        |> Bamboo.Mailer.normalize_addresses()

      %{config: config, email: email}
    end

    test "writes the sign-in line without the address or the code", %{
      config: config,
      email: email
    } do
      log = capture_log(fn -> deliver(email, Bamboo.MailgunAdapter, config) end)

      assert log =~
               "[error] Sign-in email delivery error: kind=otp_sign_in reason=Bamboo.ApiError\n"

      refute log =~ "Background email delivery error"
      refute log =~ @address
      refute log =~ @code
    end
  end

  defp sign_in_email(exit_reason) do
    Bamboo.Email.new_email(to: @address, from: "no-reply@example.org")
    |> Bamboo.Email.put_private(:sign_in_mail, :otp_sign_in)
    |> Bamboo.Email.put_private(:exit_reason, exit_reason)
  end

  defp other_email(exit_reason) do
    Bamboo.Email.new_email(to: @address, from: "no-reply@example.org")
    |> Bamboo.Email.put_private(:exit_reason, exit_reason)
  end

  defp deliver(email, adapter \\ ExitingAdapter, config \\ %{}) do
    {:ok, pid} = TaskStrategy.deliver_later(adapter, email, config)
    ref = Process.monitor(pid)
    assert_receive {:DOWN, ^ref, :process, ^pid, _}, 5_000
  end
end
