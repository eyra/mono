defmodule MicaSaas.Systems.Email.DeliveryTest do
  use Mica.DataCase, async: true
  use Oban.Testing, repo: Mica.Repo
  use Bamboo.Test

  import ExUnit.CaptureLog

  alias Systems.Email

  @args %{
    "to" => ["user@example.com"],
    "from" => "sender@example.com",
    "title" => "Title",
    "byline" => "Byline",
    "message" => "Plain message"
  }

  test "sends a notification with the default subject" do
    assert :ok = perform_job(Email.Delivery, @args)

    assert_delivered_email_matches(%{subject: "Next notification", html_body: html})
    assert html =~ "<p>Plain message</p>"
  end

  test "sends the subject and HTML part it is given" do
    args =
      Map.merge(@args, %{
        "subject" => "Custom subject",
        "html_message" => "<div>Rich <strong>text</strong></div>"
      })

    assert :ok = perform_job(Email.Delivery, args)

    assert_delivered_email_matches(%{
      subject: "Custom subject",
      html_body: html,
      text_body: text
    })

    assert html =~ "<div>Rich <strong>text</strong></div>"
    assert text =~ "Plain message"
  end

  describe "a failed delivery" do
    # Bamboo refuses a mail without recipients the way an adapter refuses one
    # it can't send: with `{:error, exception}`.
    @failing_args Map.put(@args, "to", [nil])

    test "fails the job and logs the error without the email" do
      log =
        capture_log(fn ->
          assert {:error, "Bamboo.NilRecipientsError"} =
                   perform_job(Email.Delivery, @failing_args)
        end)

      assert log =~ "Email delivery error: Bamboo.NilRecipientsError"
      refute log =~ "Plain message"
      assert_no_emails_delivered()
    end

    test "waits 1, 4, 10 and 15 minutes between the tries" do
      assert [60, 240, 600, 900] =
               Enum.map(1..4, &Email.Delivery.backoff(%Oban.Job{attempt: &1, max_attempts: 5}))
    end

    test "waits 15 minutes after a later try of a job queued with more attempts" do
      assert 900 = Email.Delivery.backoff(%Oban.Job{attempt: 7, max_attempts: 20})
    end

    test "is retried and discarded after the last try" do
      assert {:ok, %{id: id}} = @failing_args |> Email.Delivery.new() |> Oban.insert()

      capture_log(fn ->
        assert %{success: 0, failure: 4, discard: 1} =
                 Oban.drain_queue(
                   queue: :email_delivery,
                   with_scheduled: true,
                   with_recursion: true
                 )
      end)

      assert %Oban.Job{state: "discarded", attempt: 5} = Mica.Repo.get!(Oban.Job, id)
    end
  end

  test "a queued email model reaches the delivery with all its fields" do
    email = %Email.Model{
      to: ["one@example.com", "two@example.com"],
      subject: "Custom subject",
      title: "Title",
      byline: "Byline",
      message: "Plain message",
      html_message: "<div>Rich</div>"
    }

    assert {:ok, _job} = Email.Public.deliver_later!(email)
    assert [%{args: args}] = all_enqueued(worker: Email.Dispatcher)
    assert :ok = perform_job(Email.Dispatcher, args)

    assert [%{"to" => ["one@example.com"]} = delivery, %{"to" => ["two@example.com"]}] =
             all_enqueued(worker: Email.Delivery)
             |> Enum.map(& &1.args)
             |> Enum.sort_by(& &1["to"])

    assert %{"subject" => "Custom subject", "html_message" => "<div>Rich</div>"} = delivery
  end
end
