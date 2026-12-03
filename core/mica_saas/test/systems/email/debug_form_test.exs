defmodule MicaSaas.Systems.Email.DebugFormTest do
  # Swaps the mailer configuration and captures the log of every process.
  use MicaSaasWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest

  alias Mica.Factories
  alias Systems.Email

  @domain "mail.example.org"
  @body "Secret debug message for the participant"

  setup do
    bypass = Bypass.open()
    mailer = Application.fetch_env!(:mica, Email.Mailer)

    Application.put_env(:mica, Email.Mailer,
      adapter: Bamboo.MailgunAdapter,
      base_uri: "http://localhost:#{bypass.port}",
      api_key: "test-key",
      domain: @domain,
      default_from_email: "Next <no-reply@#{@domain}>"
    )

    on_exit(fn -> Application.put_env(:mica, Email.Mailer, mailer) end)

    Bypass.expect_once(bypass, "POST", "/#{@domain}/messages", fn conn ->
      Plug.Conn.resp(conn, 400, ~s({"message": "Domain is not allowed to send"}))
    end)

    %{admin: Factories.insert!(:member), recipient: Factories.insert!(:member)}
  end

  describe "a debug email that Mailgun refuses" do
    test "says so in the form", %{admin: admin, recipient: recipient} do
      {html, _log} = with_log(fn -> send_debug_email(admin, recipient) end)

      assert html =~ "The email could not be sent"
      refute html =~ "Domain is not allowed to send"
    end

    test "writes one error line without the address or the body", %{
      admin: admin,
      recipient: recipient
    } do
      log = capture_log(fn -> send_debug_email(admin, recipient) end)

      assert log =~ "[error] Debug email delivery error: reason=Bamboo.ApiError\n"
      refute log =~ recipient.email
      refute log =~ @body
    end
  end

  defp send_debug_email(admin, recipient) do
    {:ok, view, _html} =
      live_isolated(build_conn(:get, "/", nil), MicaWeb.TestComponentWrapper,
        session: %{
          "component_module" => Email.DebugForm,
          "component_id" => "debug_form",
          "component_assigns" => %{user: admin}
        }
      )

    view
    |> form("#mail_form",
      debug_model: %{to: recipient.email, subject: "Debug subject", message: @body}
    )
    |> render_submit()
  end
end
