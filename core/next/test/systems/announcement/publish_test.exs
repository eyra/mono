defmodule Next.Systems.Announcement.PublishTest do
  use Mica.DataCase, async: true
  use Oban.Testing, repo: Mica.Repo
  use Bamboo.Test

  import Ecto.Query

  alias Mica.Repo
  alias Systems.Account
  alias Next.Systems.Announcement
  alias Next.Systems.Announcement.NextActions.ReadAnnouncement
  alias Systems.Assignment.NextActions.PendingContributions
  alias Systems.NextAction

  @now NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

  setup do
    author = Factories.insert!(:admin)

    publisher = creator!("anna.publisher@example.org", "Anna de Vries")
    Factories.insert!(:license, %{user: publisher})

    unlicensed = creator!("bram.unlicensed@example.org", "Bram Jansen")
    deactivated = creator!("carla.gone@example.org", "Carla Gone", confirmed_at: nil)

    member =
      Factories.insert!(:member, %{
        email: "dirk.member@example.org",
        profile: %Account.UserProfileModel{fullname: "Dirk Member"}
      })

    %{
      author: author,
      publisher: publisher,
      unlicensed: unlicensed,
      deactivated: deactivated,
      member: member
    }
  end

  defp creator!(email, fullname, attrs \\ []) do
    Factories.insert!(
      :creator,
      Map.merge(
        %{email: email, profile: %Account.UserProfileModel{fullname: fullname}},
        Map.new(attrs)
      )
    )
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
            body: "<div>New features</div>"
          },
          attrs
        )
      )

    announcement
  end

  @publish_license %{audience_filters: [:publish]}

  # Saves the audience on the announcement and publishes it.
  defp publish(announcement, audience \\ %{}) do
    announcement
    |> with_audience(audience)
    |> Announcement.Public.publish_announcement()
  end

  defp publish!(announcement, audience \\ %{}) do
    {:ok, announcement} = publish(announcement, audience)
    assert :ok = perform_job(Announcement.DeliverJob, %{"announcement_id" => announcement.id})
    announcement
  end

  defp with_audience(announcement, audience) when audience == %{}, do: announcement

  defp with_audience(announcement, audience) do
    {:ok, announcement} = Announcement.Public.update_announcement(announcement, audience)
    announcement
  end

  defp audience_ids(audience) do
    struct(Announcement.Model, audience) |> Announcement.Public.list_audience_ids()
  end

  defp recipient_ids(%Announcement.Model{} = announcement) do
    announcement
    |> Announcement.Public.list_recipients()
    |> Enum.map(& &1.user_id)
    |> Enum.sort()
  end

  defp stored_recipient_ids(%Announcement.Model{id: id}) do
    Repo.one!(from(a in Announcement.Model, where: a.id == ^id, select: a.recipient_ids))
  end

  defp to_dos(%Account.User{id: user_id}) do
    from(na in NextAction.Model, where: na.user_id == ^user_id, order_by: na.key)
    |> Repo.all()
  end

  defp ids(users), do: users |> Enum.map(& &1.id) |> Enum.sort()

  describe "list_audience_ids/1 for a group" do
    test "has every creator with a confirmed account", ctx do
      assert Enum.sort(audience_ids(%{audience: :group})) ==
               ids([ctx.publisher, ctx.unlicensed])
    end

    test "Publish license narrows it to creators with a Publish license", %{publisher: publisher} do
      assert audience_ids(%{audience: :group, audience_filters: [:publish]}) == [publisher.id]
    end
  end

  describe "list_audience_ids/1 for specific people" do
    test "has exactly the people added, in the order they were added", ctx do
      assert audience_ids(%{
               audience: :people,
               audience_user_ids: [ctx.unlicensed.id, ctx.publisher.id]
             }) == [ctx.unlicensed.id, ctx.publisher.id]
    end

    test "leaves out deactivated accounts, non-creators and accounts that are gone", ctx do
      gone_id = Repo.aggregate(Account.User, :max, :id) + 1

      assert audience_ids(%{
               audience: :people,
               audience_user_ids: [ctx.deactivated.id, ctx.member.id, gone_id, ctx.publisher.id]
             }) == [ctx.publisher.id]
    end

    test "is empty when nobody was added" do
      assert audience_ids(%{audience: :people, audience_user_ids: []}) == []
    end
  end

  describe "publish_announcement/1" do
    test "fixes the audience and queues the delivery", %{author: author, publisher: publisher} do
      announcement = announcement!(author)

      assert {:ok, %Announcement.Model{published_at: %DateTime{}, recipient_ids: recipient_ids}} =
               publish(announcement, @publish_license)

      assert recipient_ids == [publisher.id]

      assert_enqueued(
        worker: Announcement.DeliverJob,
        args: %{"announcement_id" => announcement.id}
      )

      assert %{published_at: %DateTime{}} = Announcement.Public.get_announcement!(announcement.id)
      assert stored_recipient_ids(announcement) == [publisher.id]
    end

    test "publishes to exactly the people added", ctx do
      announcement = announcement!(ctx.author)

      assert {:ok, %Announcement.Model{recipient_ids: recipient_ids}} =
               publish(announcement, %{audience: :people, audience_user_ids: [ctx.unlicensed.id]})

      assert recipient_ids == [ctx.unlicensed.id]
    end

    test "nobody added leaves it unpublished, with the error on the people", %{author: author} do
      announcement = announcement!(author)

      assert {:error, %Ecto.Changeset{} = changeset} =
               publish(announcement, %{audience: :people, audience_user_ids: []})

      assert errors_on(changeset) == %{audience_user_ids: ["Add at least one person."]}
      assert %{published_at: nil} = Announcement.Public.get_announcement!(announcement.id)
      assert stored_recipient_ids(announcement) == []

      refute_enqueued(worker: Announcement.DeliverJob)
    end

    test "a group without anyone in it leaves it unpublished, with the error on the group", %{
      author: author
    } do
      announcement = announcement!(author)

      assert {:error, changeset} = publish(announcement, %{audience_filters: [:publish, :pay_in]})

      assert %{audience: [_]} = errors_on(changeset)
      refute_enqueued(worker: Announcement.DeliverJob)
    end

    test "an empty title, summary or text leaves it unpublished, with an error on each", %{
      author: author
    } do
      {:ok, draft} = Announcement.Public.create_announcement(author)

      assert {:error, changeset} = publish(draft)

      assert errors_on(changeset) == %{
               title: ["This can't be empty."],
               summary: ["This can't be empty."],
               body: ["This can't be empty."]
             }

      assert %{published_at: nil} = Announcement.Public.get_announcement!(draft.id)
      refute_enqueued(worker: Announcement.DeliverJob)
    end

    test "a title of only spaces counts as empty", %{author: author} do
      draft = announcement!(author, %{title: "   "})

      assert {:error, changeset} = publish(draft)
      assert %{title: [_]} = errors_on(changeset)
    end

    test "publishes once", %{author: author} do
      announcement = announcement!(author)
      {:ok, published} = publish(announcement)

      assert {:error, :already_published} = publish(published)
      assert {:error, :already_published} = publish(announcement)

      assert [_] = all_enqueued(worker: Announcement.DeliverJob)
    end

    test "refuses a copy saved since it was loaded, so it publishes what the page shows", ctx do
      loaded = announcement!(ctx.author)

      {:ok, _} =
        Announcement.Public.update_announcement(loaded, %{
          audience: :people,
          audience_user_ids: [ctx.unlicensed.id]
        })

      assert {:error, :changed_since_loaded} = Announcement.Public.publish_announcement(loaded)
      assert %{published_at: nil} = Announcement.Public.get_announcement!(loaded.id)
      refute_enqueued(worker: Announcement.DeliverJob)
    end

    test "sends no email", %{author: author} do
      publish!(announcement!(author, %{priority: :high}))

      assert all_enqueued(worker: Systems.Email.Dispatcher) == []
    end
  end

  describe "the audience of a draft" do
    test "is a group of all creators unless chosen", %{author: author} do
      assert %{audience: :group, audience_filters: [], audience_user_ids: []} =
               announcement!(author)
    end

    test "may be saved without any text", %{author: author} do
      assert {:ok, %{title: "", summary: "", body: "", published_at: nil}} =
               Announcement.Public.create_announcement(author)
    end

    test "is kept as saved", ctx do
      draft = announcement!(ctx.author)

      {:ok, _} =
        Announcement.Public.update_announcement(draft, %{
          audience: :people,
          audience_user_ids: [ctx.publisher.id, ctx.unlicensed.id]
        })

      assert %{audience: :people, audience_user_ids: user_ids} =
               Announcement.Public.get_announcement!(draft.id)

      assert user_ids == [ctx.publisher.id, ctx.unlicensed.id]
    end

    test "is not copied into a new announcement", ctx do
      draft =
        announcement!(ctx.author, %{audience: :people, audience_user_ids: [ctx.publisher.id]})

      assert %{audience: :group, audience_user_ids: []} = Announcement.Model.copy(draft)
    end
  end

  describe "update_announcement/2" do
    test "changes the title, summary and body of a published announcement", %{author: author} do
      published = publish!(announcement!(author))

      assert {:ok, %{title: "Release notes, corrected"}} =
               Announcement.Public.update_announcement(published, %{
                 title: "Release notes, corrected",
                 summary: "What really changed",
                 body: "<div>Fixed features</div>"
               })

      assert %{
               title: "Release notes, corrected",
               summary: "What really changed",
               body: "<div>Fixed features</div>",
               published_at: published_at
             } = Announcement.Public.get_announcement!(published.id)

      assert published_at == published.published_at
    end

    test "sends nothing again and keeps every read status", %{
      author: author,
      publisher: publisher,
      unlicensed: unlicensed
    } do
      published = publish!(announcement!(author))
      read = Announcement.Public.get_received(publisher, published.id)
      %{read_at: read_at} = Announcement.Public.mark_read(read)
      enqueued = all_enqueued()

      assert {:ok, _} =
               Announcement.Public.update_announcement(published, %{title: "Corrected"})

      assert [%{read_at: ^read_at}] =
               Repo.all(from(r in Announcement.RecipientModel, where: r.user_id == ^publisher.id))

      assert %{read_at: nil} = Announcement.Public.get_received(unlicensed, published.id)
      assert to_dos(publisher) == []
      assert [%{key: key}] = to_dos(unlicensed)
      assert key == ReadAnnouncement.key(published.id)

      assert all_enqueued() == enqueued
      assert_no_emails_delivered()
    end

    test "changes the priority and kind of a published announcement", %{author: author} do
      published = publish!(announcement!(author))

      assert {:ok, %{priority: :high}} =
               Announcement.Public.update_announcement(published, %{
                 "priority" => "high",
                 "kind" => "release_notes"
               })
    end

    test "a priority changed before the delivery gives the To-dos that priority", ctx do
      {:ok, published} = publish(announcement!(ctx.author))
      {:ok, _} = Announcement.Public.update_announcement(published, %{priority: :high})

      assert :ok = perform_job(Announcement.DeliverJob, %{"announcement_id" => published.id})

      assert [%NextAction.Model{priority: :high}] = to_dos(ctx.publisher)
    end

    test "a new priority moves the unread To-dos at once", ctx do
      published = publish!(announcement!(ctx.author))
      assert [%NextAction.Model{priority: :low}] = to_dos(ctx.publisher)

      {:ok, published} = Announcement.Public.update_announcement(published, %{priority: :high})
      assert [%NextAction.Model{priority: :high}] = to_dos(ctx.publisher)

      {:ok, _} = Announcement.Public.update_announcement(published, %{priority: :normal})
      assert [%NextAction.Model{priority: :low}] = to_dos(ctx.publisher)
    end

    test "a published announcement can't lose its title, summary or text", %{author: author} do
      published = publish!(announcement!(author))

      assert {:error, %Ecto.Changeset{} = changeset} =
               Announcement.Public.update_announcement(published, %{
                 title: "",
                 body: "<div></div>"
               })

      assert %{title: [_], body: [_]} = errors_on(changeset)
      assert %{title: "Release notes"} = Announcement.Public.get_announcement!(published.id)
    end

    test "accepts the priority and kind it already has", %{author: author} do
      published = publish!(announcement!(author))

      assert {:ok, %{title: "Corrected"}} =
               Announcement.Public.update_announcement(published, %{
                 "kind" => "release_notes",
                 "priority" => "normal",
                 "title" => "Corrected"
               })
    end

    test "refuses a second form on a copy that a first form has saved since", %{author: author} do
      loaded = publish!(announcement!(author))
      form = %{"title" => "Release notes", "summary" => "What changed"}

      assert {:ok, _} =
               Announcement.Public.update_announcement(
                 loaded,
                 Map.merge(form, %{"title" => "Release notes, corrected"})
               )

      assert {:error, :changed_since_loaded} =
               Announcement.Public.update_announcement(
                 loaded,
                 Map.merge(form, %{"body" => "<div>New features, link fixed</div>"})
               )

      assert %{title: "Release notes, corrected", body: "<div>New features</div>"} =
               Announcement.Public.get_announcement!(loaded.id)
    end

    test "refuses a second form on a draft that a first form has saved since", %{author: author} do
      loaded = announcement!(author)

      assert {:ok, saved} =
               Announcement.Public.update_announcement(loaded, %{title: "Release notes, v2"})

      assert {:error, :changed_since_loaded} =
               Announcement.Public.update_announcement(loaded, %{summary: "Other summary"})

      assert {:ok, _} = Announcement.Public.update_announcement(saved, %{summary: "Next summary"})

      assert %{title: "Release notes, v2", summary: "Next summary"} =
               Announcement.Public.get_announcement!(loaded.id)
    end

    test "never changes who received it", %{author: author, publisher: publisher, member: member} do
      published = publish!(announcement!(author), @publish_license)

      {:ok, _} =
        Announcement.Public.update_announcement(published, %{
          recipient_ids: [member.id],
          published_at: nil
        })

      assert stored_recipient_ids(published) == [publisher.id]
      assert %{published_at: %DateTime{}} = Announcement.Public.get_announcement!(published.id)
    end

    test "a new audience gives newcomers a To-do and takes the unread one from who leaves",
         ctx do
      published =
        publish!(announcement!(ctx.author), %{
          audience: :people,
          audience_user_ids: [ctx.publisher.id, ctx.unlicensed.id]
        })

      newcomer = creator!("eva.new@example.org", "Eva New")

      assert {:ok, _} =
               Announcement.Public.update_announcement(published, %{
                 audience_user_ids: [ctx.publisher.id, newcomer.id]
               })

      assert stored_recipient_ids(published) == [ctx.publisher.id, newcomer.id]
      assert recipient_ids(published) == ids([ctx.publisher, newcomer])
      assert [%{key: key}] = to_dos(newcomer)
      assert key == ReadAnnouncement.key(published.id)
      assert to_dos(ctx.unlicensed) == []
      assert [_] = to_dos(ctx.publisher)
      assert Announcement.Public.get_received(ctx.unlicensed, published.id) == nil
    end

    test "someone who read it and leaves the audience keeps it as read", ctx do
      published =
        publish!(announcement!(ctx.author), %{
          audience: :people,
          audience_user_ids: [ctx.publisher.id, ctx.unlicensed.id]
        })

      %{read_at: read_at} =
        ctx.unlicensed
        |> Announcement.Public.get_received(published.id)
        |> Announcement.Public.mark_read()

      {:ok, _} =
        Announcement.Public.update_announcement(published, %{
          audience_user_ids: [ctx.publisher.id]
        })

      assert %{read_at: ^read_at} = Announcement.Public.get_received(ctx.unlicensed, published.id)
      assert stored_recipient_ids(published) == [ctx.publisher.id]
    end

    test "a group that changes gives its new members a To-do", ctx do
      published = publish!(announcement!(ctx.author), @publish_license)
      assert to_dos(ctx.unlicensed) == []

      {:ok, _} = Announcement.Public.update_announcement(published, %{audience_filters: []})

      assert [_] = to_dos(ctx.unlicensed)

      assert stored_recipient_ids(published) |> Enum.sort() ==
               ids([ctx.publisher, ctx.unlicensed])
    end

    test "refuses an audience without anyone in it once published", ctx do
      published = publish!(announcement!(ctx.author), @publish_license)

      assert {:error, %Ecto.Changeset{} = changeset} =
               Announcement.Public.update_announcement(published, %{
                 audience: :people,
                 audience_user_ids: [ctx.member.id]
               })

      assert %{audience_user_ids: ["Add at least one person."]} = errors_on(changeset)
      assert stored_recipient_ids(published) == [ctx.publisher.id]
      assert [_] = to_dos(ctx.publisher)
    end

    test "refuses a copy loaded before it was published", %{author: author} do
      announcement = announcement!(author)
      {:ok, _} = publish(announcement)

      assert {:error, :already_published} =
               Announcement.Public.update_announcement(announcement, %{
                 title: "Changed",
                 priority: :high
               })

      assert %{title: "Release notes", priority: :normal} =
               Announcement.Public.get_announcement!(announcement.id)
    end
  end

  describe "reading announcements" do
    test "leaves the audience out", %{author: author} do
      %{id: id} = publish!(announcement!(author))

      assert %{recipient_ids: []} = Announcement.Public.get_announcement!(id)
      assert [%{recipient_ids: []}] = Announcement.Public.list_announcements()
    end

    test "count_audiences/1 counts each announcement's audience", %{author: author} do
      published = publish!(announcement!(author, %{title: "Published"}))
      draft = announcement!(author, %{title: "Draft"})

      assert Announcement.Public.count_audiences([published, draft]) == %{
               published.id => 2,
               draft.id => 0
             }
    end
  end

  describe "delivery" do
    test "gives each recipient a recipient row and one To-do", ctx do
      %{id: id} = announcement = publish!(announcement!(ctx.author))

      assert recipient_ids(announcement) == ids([ctx.publisher, ctx.unlicensed])

      for user <- [ctx.publisher, ctx.unlicensed] do
        assert [%NextAction.Model{action: action, key: key, params: params, count: 1}] =
                 to_dos(user)

        assert action == to_string(ReadAnnouncement)
        assert key == ReadAnnouncement.key(id)
        assert params == %{"announcement_id" => id}

        assert [%{title: "Release notes", description: "What changed", cta_action: cta_action}] =
                 NextAction.Public.list_next_actions(user)

        assert cta_action == %{type: :redirect, to: "/announcement/#{id}"}
      end

      for user <- [ctx.deactivated, ctx.member, ctx.author] do
        assert to_dos(user) == []
      end
    end

    test "the recipient count shown before publishing is the number of recipients", ctx do
      count = length(audience_ids(Map.put(@publish_license, :audience, :group)))
      announcement = publish!(announcement!(ctx.author), @publish_license)

      assert length(recipient_ids(announcement)) == count
    end

    test "a high announcement's To-do has high priority", ctx do
      publish!(announcement!(ctx.author, %{priority: :high}), @publish_license)

      assert [%NextAction.Model{priority: :high}] = to_dos(ctx.publisher)
    end

    test "a normal announcement's To-do has low priority", ctx do
      publish!(announcement!(ctx.author, %{priority: :normal}), @publish_license)

      assert [%NextAction.Model{priority: :low}] = to_dos(ctx.publisher)
    end

    test "other To-dos keep their priority", ctx do
      NextAction.Public.create_next_action(ctx.publisher, PendingContributions, key: "other")

      publish!(announcement!(ctx.author, %{priority: :high}), @publish_license)
      publish!(announcement!(ctx.author, %{priority: :normal}), @publish_license)

      assert %NextAction.Model{priority: :normal} =
               Repo.get_by!(NextAction.Model, user_id: ctx.publisher.id, key: "other")
    end

    test "publishing to yourself reaches only your account", %{author: author} do
      admin = Repo.update!(Ecto.Changeset.change(author, creator: true))

      announcement =
        publish!(announcement!(admin), %{audience: :people, audience_user_ids: [admin.id]})

      assert recipient_ids(announcement) == [admin.id]
      assert [_] = to_dos(admin)
    end

    test "publishing twice to the same audience gives two To-dos", ctx do
      first = publish!(announcement!(ctx.author, %{title: "First"}), @publish_license)
      second = publish!(announcement!(ctx.author, %{title: "Second"}), @publish_license)

      assert Enum.map(to_dos(ctx.publisher), & &1.key) ==
               Enum.sort([ReadAnnouncement.key(first.id), ReadAnnouncement.key(second.id)])

      assert ctx.publisher
             |> NextAction.Public.list_next_actions()
             |> Enum.map(& &1.title)
             |> Enum.sort() ==
               ["First", "Second"]
    end

    test "a creator who signs up later gets nothing", %{author: author} do
      {:ok, announcement} =
        publish(announcement!(author))

      later = creator!("eva.later@example.org", "Eva Later")

      assert :ok = perform_job(Announcement.DeliverJob, %{"announcement_id" => announcement.id})

      refute later.id in recipient_ids(announcement)
      assert to_dos(later) == []
    end

    test "skips recipients whose account is gone", %{author: author, publisher: publisher} do
      {:ok, announcement} =
        publish(announcement!(author), @publish_license)

      gone_id = Repo.aggregate(Account.User, :max, :id) + 1

      from(a in Announcement.Model, where: a.id == ^announcement.id)
      |> Repo.update_all(set: [recipient_ids: [publisher.id, gone_id]])

      assert :ok = perform_job(Announcement.DeliverJob, %{"announcement_id" => announcement.id})

      assert recipient_ids(announcement) == [publisher.id]
    end

    test "running it again adds nothing", %{author: author, publisher: publisher} do
      announcement = publish!(announcement!(author))

      assert {:ok, 0} = Announcement.Public.deliver_announcement(announcement.id)

      assert [%NextAction.Model{count: 1}] = to_dos(publisher)
      assert length(recipient_ids(announcement)) == 2
    end

    test "does nothing for an unpublished or unknown announcement", %{author: author} do
      announcement = announcement!(author)

      assert {:ok, 0} = Announcement.Public.deliver_announcement(announcement.id)
      assert {:ok, 0} = Announcement.Public.deliver_announcement(-1)
      assert recipient_ids(announcement) == []
    end

    test "reaches a large audience", %{author: author} do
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
      announcement = publish!(announcement!(author))

      assert length(announcement.recipient_ids) == 1_202
      assert length(recipient_ids(announcement)) == 1_202

      action = to_string(ReadAnnouncement)
      key = ReadAnnouncement.key(announcement.id)

      assert 1_202 ==
               Repo.aggregate(
                 from(na in NextAction.Model, where: na.action == ^action and na.key == ^key),
                 :count
               )
    end
  end
end
