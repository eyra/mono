defmodule Next.Systems.Announcement.EmailTest do
  use Mica.DataCase, async: true
  use Oban.Testing, repo: Mica.Repo

  import Ecto.Query

  alias Mica.Repo
  alias Systems.Account
  alias Next.Systems.Announcement
  alias Systems.Email
  alias Systems.NextAction

  @now NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

  @body """
  <div>New: <strong>exports</strong> &amp; filters.<br>Read the guide.</div>\
  <ul><li>Faster</li><li>Simpler</li></ul>\
  <div><a href="https://example.org/guide">The guide</a></div>\
  """

  setup do
    author = Factories.insert!(:admin)
    anna = creator!("anna@example.org")
    bram = creator!("bram@example.org")

    %{author: author, anna: anna, bram: bram}
  end

  defp creator!(email) do
    Factories.insert!(:creator, %{email: email, confirmed_at: @now})
  end

  defp announcement!(author, attrs \\ %{}) do
    {:ok, announcement} =
      Announcement.Public.create_announcement(
        author,
        Map.merge(
          %{
            kind: :release_notes,
            title: "Release notes",
            summary: "What changed",
            body: @body,
            priority: :high
          },
          attrs
        )
      )

    announcement
  end

  defp publish!(announcement) do
    {:ok, announcement} = Announcement.Public.publish_announcement(announcement)
    assert :ok = perform_job(Announcement.DeliverJob, %{"announcement_id" => announcement.id})
    announcement
  end

  defp email!(announcement) do
    {:ok, emailed} = Announcement.Public.send_email(announcement)
    emailed
  end

  defp dispatcher_jobs, do: all_enqueued(worker: Email.Dispatcher)

  defp queued_addresses do
    dispatcher_jobs()
    |> Enum.flat_map(fn %{args: %{"to" => to}} -> to end)
    |> Enum.sort()
  end

  # Runs the email pipeline: each dispatcher job, then each delivery job.
  defp send_emails do
    for %{args: args} <- dispatcher_jobs() do
      assert :ok = perform_job(Email.Dispatcher, args)
    end

    for %{args: args} <- all_enqueued(worker: Email.Delivery) do
      assert :ok = perform_job(Email.Delivery, args)
    end

    delivered_emails([])
  end

  defp delivered_emails(emails) do
    receive do
      {:delivered_email, email} -> delivered_emails([email | emails])
    after
      0 -> Enum.sort_by(emails, & &1.to)
    end
  end

  describe "send_email/1" do
    test "queues one email per recipient and records when and to how many", %{author: author} do
      announcement = publish!(announcement!(author))

      assert %{last_emailed_at: %DateTime{}, last_emailed_count: 2} = email!(announcement)
      assert queued_addresses() == ["anna@example.org", "bram@example.org"]

      assert %{last_emailed_count: 2} = Announcement.Public.get_announcement!(announcement.id)
    end

    test "sends the title, the full body and a link", %{author: author} do
      %{id: id} = author |> announcement!() |> publish!() |> email!()
      url = NextWeb.Endpoint.url() <> "/announcement/#{id}"

      assert [
               %{to: [nil: "anna@example.org"], subject: "Release notes"},
               %{to: [nil: "bram@example.org"], subject: "Release notes", html_body: html} =
                 email
             ] = send_emails()

      text = email.text_body

      assert html =~ "Release notes"
      assert html =~ "<strong>exports</strong> &amp; filters."
      assert html =~ "<li>Simpler</li>"
      assert html =~ ~s(<a href="#{url}">Read this announcement in Next</a>)

      assert text =~ "Release notes\n\nNew: exports & filters."
      assert text =~ "New: exports & filters.\nRead the guide.\n\n- Faster\n- Simpler"
      assert text =~ "The guide (https://example.org/guide)"
      assert text =~ "Read this announcement in Next:\n#{url}"
      refute text =~ "<"
    end

    test "leaves out the summary", %{author: author} do
      author |> announcement!(%{summary: "A short summary"}) |> publish!() |> email!()

      assert [_, %{html_body: html, text_body: text}] = send_emails()

      refute html =~ "A short summary"
      refute html =~ ~s(class="subheader")
      assert html =~ "<strong>exports</strong> &amp; filters."
      assert html =~ "Read this announcement in Next"

      refute text =~ "A short summary"
      assert text =~ "New: exports & filters."
      assert text =~ "Read this announcement in Next:\n"
    end

    test "sends the current text, and again each time", %{author: author} do
      published = author |> announcement!() |> publish!()
      email!(published)

      {:ok, changed} =
        Announcement.Public.update_announcement(published, %{title: "Release notes, v2"})

      assert %{last_emailed_count: 2} = email!(changed)

      assert ["Release notes", "Release notes", "Release notes, v2", "Release notes, v2"] =
               send_emails() |> Enum.map(& &1.subject) |> Enum.sort()
    end

    test "is the same for a normal and a high priority", %{author: author} do
      author |> announcement!(%{priority: :normal}) |> publish!() |> email!()

      assert queued_addresses() == ["anna@example.org", "bram@example.org"]
    end

    test "skips recipients whose account is gone", %{author: author, anna: anna} do
      published = author |> announcement!() |> publish!()
      gone_id = Repo.aggregate(Account.User, :max, :id) + 1

      from(a in Announcement.Model, where: a.id == ^published.id)
      |> Repo.update_all(set: [recipient_ids: [anna.id, gone_id]])

      assert %{last_emailed_count: 1} = email!(published)
      assert queued_addresses() == ["anna@example.org"]
    end

    test "goes to the audience as it is now", %{author: author, anna: anna, bram: bram} do
      published =
        author
        |> announcement!(%{audience: :people, audience_user_ids: [anna.id]})
        |> publish!()

      {:ok, changed} =
        Announcement.Public.update_announcement(published, %{audience_user_ids: [bram.id]})

      assert %{last_emailed_count: 1} = email!(changed)
      assert queued_addresses() == ["bram@example.org"]
    end

    test "refuses a draft", %{author: author} do
      assert {:error, :not_published} = Announcement.Public.send_email(announcement!(author))
      assert dispatcher_jobs() == []
    end

    test "reaches a large audience in batches, once each", %{author: author} do
      rows =
        for i <- 1..1_200 do
          %{
            email: "creator#{i}@example.org",
            displayname: "Creator",
            hashed_password: "not-used",
            creator: true,
            confirmed_at: @now,
            inserted_at: @now,
            updated_at: @now
          }
        end

      {1_200, _} = Repo.insert_all(Account.User, rows)
      assert %{last_emailed_count: 1_202} = author |> announcement!() |> publish!() |> email!()

      assert length(dispatcher_jobs()) == 3

      addresses = queued_addresses()
      assert length(addresses) == 1_202
      assert addresses == Enum.uniq(addresses)
    end

    test "sending the emails leaves the announcement unread", %{author: author, anna: anna} do
      announcement = author |> announcement!() |> publish!() |> email!()
      send_emails()

      for recipient <- Announcement.Public.list_recipients(announcement) do
        assert recipient.read_at == nil
      end

      assert [_] = NextAction.Public.list_next_actions(anna)
    end
  end

  describe "publishing" do
    test "queues no email, whatever the priority", %{author: author} do
      announcement = publish!(announcement!(author, %{priority: :high}))

      assert length(Announcement.Public.list_recipients(announcement)) == 2
      assert dispatcher_jobs() == []
      assert %{last_emailed_at: nil} = Announcement.Public.get_announcement!(announcement.id)
    end
  end

  describe "EmailTemplate.email/1" do
    test "links to the announcement page without anything that marks it read", %{
      author: author
    } do
      %{id: id} = announcement = announcement!(author)

      assert %Email.Model{subject: "Release notes", html_message: html} =
               Announcement.EmailTemplate.email(announcement)

      assert [url] = Regex.run(~r/href="([^"]+announcement[^"]*)"/, html, capture: :all_but_first)
      assert url == NextWeb.Endpoint.url() <> "/announcement/#{id}"
    end

    test "puts the link a blank line below the body, in the body's own style", %{
      author: author
    } do
      assert %Email.Model{html_message: html} =
               Announcement.EmailTemplate.email(announcement!(author))

      # The email layout styles the first `p` as a larger lead paragraph.
      refute html =~ "<p"

      assert html =~
               ~r|</div>\s*<div><br\s*/?><a href="[^"]+">Read this announcement in Next</a></div>\s*\z|
    end

    test "a body stored before cleaning existed is sent cleaned", %{author: author} do
      announcement = %{
        announcement!(author)
        | body: ~s|<div>Hi<script>alert(1)</script> <a href="javascript:alert(1)">x</a></div>|
      }

      assert %Email.Model{html_message: html, message: text} =
               Announcement.EmailTemplate.email(announcement)

      assert html =~ ~s|<div>Hi <a target="_blank">x</a></div>|
      refute html =~ "alert"
      refute text =~ "alert"
    end

    test "is in Dutch in the nl locale", %{author: author} do
      email =
        Gettext.with_locale(MicaWeb.Gettext, "nl", fn ->
          Announcement.EmailTemplate.email(announcement!(author))
        end)

      assert email.html_message =~ "Lees deze aankondiging in Next"
      assert email.message =~ "Lees deze aankondiging in Next"
    end
  end

  describe "EmailTemplate.to_text/1" do
    test "keeps paragraphs, line breaks, list items and link addresses" do
      html =
        "<h1>Heading</h1><div>One<br>Two</div><blockquote>Quote</blockquote>" <>
          "<ol><li>First</li><li>Second</li></ol>" <>
          ~s(<div><a href="https://example.org">https://example.org</a> &lt;b&gt;</div>)

      assert Announcement.EmailTemplate.to_text(html) ==
               "Heading\n\nOne\nTwo\n\nQuote\n\n- First\n- Second\n\nhttps://example.org <b>"
    end
  end
end
