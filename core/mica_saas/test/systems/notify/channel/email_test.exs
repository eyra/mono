defmodule MicaSaas.Systems.Notify.Channel.EmailTest do
  # Swaps the mailer configuration and captures the log of every process.
  use Mica.DataCase, async: false

  import ExUnit.CaptureLog

  alias Mica.Factories
  alias Systems.Notify

  @domain "mail.example.org"
  @reason "Your photos were too blurry to use"

  setup do
    bypass = Bypass.open()
    mailer = Application.fetch_env!(:mica, Systems.Email.Mailer)

    Application.put_env(:mica, Systems.Email.Mailer,
      adapter: Bamboo.MailgunAdapter,
      base_uri: "http://localhost:#{bypass.port}",
      api_key: "test-key",
      domain: @domain,
      default_from_email: "Next <no-reply@#{@domain}>",
      deliver_later_strategy: Systems.Email.TaskStrategy
    )

    on_exit(fn -> Application.put_env(:mica, Systems.Email.Mailer, mailer) end)

    %{bypass: bypass, user: Factories.insert!(:member)}
  end

  describe "a contribution-declined mail that Mailgun refuses" do
    setup %{bypass: bypass} do
      Bypass.expect_once(bypass, "POST", "/#{@domain}/messages", fn conn ->
        Plug.Conn.resp(conn, 400, ~s({"message": "Domain is not allowed to send"}))
      end)
    end

    test "writes one delivery error line", %{user: user} do
      log = capture_log(fn -> deliver(user) end)

      assert log =~
               "[error] Background email delivery error: template=contribution_declined reason=Bamboo.ApiError"

      assert length(String.split(log, "Background email delivery error")) == 2
    end

    test "leaves the address, the subject and the body out of the log", %{user: user} do
      log = capture_log(fn -> deliver(user) end)

      refute log =~ user.email
      refute log =~ "Your contribution was declined"
      refute log =~ @reason
    end
  end

  test "a contribution-declined mail that Mailgun accepts arrives and writes no error line", %{
    bypass: bypass,
    user: user
  } do
    test = self()

    Bypass.expect_once(bypass, "POST", "/#{@domain}/messages", fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(test, {:mailgun, URI.decode_query(body)})
      Plug.Conn.resp(conn, 200, ~s({"id": "<1@#{@domain}>", "message": "Queued. Thank you."}))
    end)

    log = capture_log(fn -> deliver(user) end)

    assert_received {:mailgun, %{"to" => to, "subject" => subject, "text" => text}}
    assert to =~ user.email
    assert subject == "Your contribution was declined"
    assert text =~ @reason
    refute log =~ "email delivery error"
  end

  defp deliver(user) do
    message = %Notify.MessageModel{
      payload: %{
        "factory_fn" => "contribution_declined",
        "subject_user_id" => user.id,
        "metadata" => %{"rejected_message" => @reason}
      }
    }

    assert :ok = Notify.Channel.Email.deliver(message)
    await_deliveries()
  end

  defp await_deliveries do
    Bamboo.TaskSupervisorStrategy.supervisor_name()
    |> Task.Supervisor.children()
    |> Enum.each(fn pid ->
      ref = Process.monitor(pid)
      assert_receive {:DOWN, ^ref, :process, ^pid, _}, 5_000
    end)
  end
end
