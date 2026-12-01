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

  test "another email whose delivery exits writes no sign-in line" do
    email =
      Bamboo.Email.new_email(to: @address, from: "no-reply@example.org")
      |> Bamboo.Email.put_private(:exit_reason, :noproc)

    log = capture_log(fn -> deliver(email) end)

    refute log =~ "Sign-in email delivery error"
  end

  defp sign_in_email(exit_reason) do
    Bamboo.Email.new_email(to: @address, from: "no-reply@example.org")
    |> Bamboo.Email.put_private(:sign_in_mail, :otp_sign_in)
    |> Bamboo.Email.put_private(:exit_reason, exit_reason)
  end

  defp deliver(email) do
    {:ok, pid} = TaskStrategy.deliver_later(ExitingAdapter, email, %{})
    ref = Process.monitor(pid)
    assert_receive {:DOWN, ^ref, :process, ^pid, _}, 5_000
  end
end
