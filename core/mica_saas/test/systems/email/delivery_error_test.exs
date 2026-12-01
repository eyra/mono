defmodule MicaSaas.Systems.Email.DeliveryErrorTest do
  # Swaps the mailer's adapter in the application env.
  use Mica.DataCase, async: false
  use Oban.Testing, repo: Mica.Repo

  import ExUnit.CaptureLog

  alias Systems.Email

  # Fails the way `Bamboo.SesAdapter` does: with ExAws's error, inspected.
  defmodule SesStyleAdapter do
    @behaviour Bamboo.Adapter

    @impl Bamboo.Adapter
    def deliver(_email, %{error: error}),
      do: {:error, Bamboo.ApiError.build_api_error(inspect(error))}

    @impl Bamboo.Adapter
    def handle_config(config), do: config

    @impl Bamboo.Adapter
    def supports_attachments?, do: true
  end

  @address "participant.private@example.org"
  @content "Secret study message for the participant"

  @args %{
    "to" => [@address],
    "from" => "researcher@example.org",
    "title" => "Title",
    "byline" => "Byline",
    "message" => @content,
    "subject" => "Subject"
  }

  setup do
    original = Application.get_env(:mica, Email.Mailer)
    on_exit(fn -> Application.put_env(:mica, Email.Mailer, original) end)
  end

  describe "through Mailgun" do
    setup do
      bypass = Bypass.open()

      Application.put_env(:mica, Email.Mailer,
        adapter: Bamboo.MailgunAdapter,
        base_uri: "http://localhost:#{bypass.port}",
        api_key: "key-test",
        domain: "mail.example.com",
        default_from_email: "Next <no-reply@mail.example.com>"
      )

      {:ok, bypass: bypass}
    end

    test "an HTTP error logs and keeps neither the address nor the email", %{bypass: bypass} do
      Bypass.expect_once(bypass, fn conn ->
        Plug.Conn.resp(conn, 400, ~s({"message": "to parameter is not a valid address"}))
      end)

      assert_reason("Bamboo.ApiError: Mailgun answered with an error")
    end

    test "a transport error logs the error", %{bypass: bypass} do
      Bypass.down(bypass)

      assert_reason("Bamboo.ApiError: :econnrefused")
    end
  end

  describe "with an SES-style error" do
    test "an HTTP error logs its status" do
      use_ses_style_error({:http_error, 400, "<Message>Rejected: #{@address}</Message>"})

      assert_reason("Bamboo.ApiError: HTTP 400")
    end

    test "an AWS error logs its type" do
      use_ses_style_error({"MessageRejected", "Email address is not verified: #{@address}"})

      assert_reason("Bamboo.ApiError: MessageRejected")
    end

    test "a transport error logs the error" do
      use_ses_style_error(%{reason: :timeout})

      assert_reason("Bamboo.ApiError: :timeout")
    end

    test "an error of another shape logs no detail" do
      use_ses_style_error({:unexpected, @address})

      assert_reason("Bamboo.ApiError: unknown")
    end
  end

  defp use_ses_style_error(error) do
    Application.put_env(:mica, Email.Mailer,
      adapter: SesStyleAdapter,
      error: error,
      default_from_email: "no-reply@example.com"
    )
  end

  defp assert_reason(reason) do
    {result, log} = with_log(fn -> perform_job(Email.Delivery, @args) end)

    assert {:error, ^reason} = result
    assert log =~ "Email delivery error: #{reason}"

    job_error = Exception.message(Oban.PerformError.exception({Email.Delivery, result}))

    for text <- [log, job_error] do
      refute text =~ @address
      refute text =~ @content
    end
  end
end
