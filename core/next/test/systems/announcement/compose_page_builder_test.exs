defmodule Next.Systems.Announcement.ComposePageBuilderTest do
  use Mica.DataCase, async: false
  use Mica.FeatureFlags.Test

  alias Next.Systems.Announcement

  @attrs %{
    kind: :release_notes,
    summary: "What changed",
    body: "<div>New features</div>",
    priority: :normal
  }

  setup do
    set_feature_flag(:announcements, true)
    %{admin: Factories.insert!(:admin)}
  end

  defp create!(author, attrs) do
    {:ok, announcement} =
      Announcement.Public.create_announcement(author, Map.merge(@attrs, attrs))

    announcement
  end

  defp published!(author, attrs \\ %{}) do
    {:ok, published} =
      author
      |> create!(Map.merge(%{title: "Published"}, attrs))
      |> Announcement.Public.publish_announcement()

    published
  end

  defp composing(user, assigns) do
    announcement = Map.fetch!(assigns, :announcement)

    Announcement.ComposePageBuilder.view_model(
      announcement,
      Map.put(assigns, :current_user, user)
    )
  end

  defp draft(user, assigns \\ %{}) do
    composing(user, Map.put_new(assigns, :announcement, create!(user, %{title: "Draft"})))
  end

  test "has one heading for a draft and a published announcement", %{admin: admin} do
    Factories.insert!(:creator)

    assert %{heading: "Announcement"} = draft(admin)
    assert %{heading: "Announcement"} = composing(admin, %{announcement: published!(admin)})
  end

  test "builds no audience and no published part when the flag is off", %{admin: admin} do
    Factories.insert!(:creator)
    published = published!(admin)
    set_feature_flag(:announcements, false)

    assert %{allowed?: false, audience: nil, published: nil} = draft(admin)

    assert %{allowed?: false, audience: nil, published: nil} =
             composing(admin, %{announcement: published})
  end

  test "builds no audience for a user who is not a system admin", %{admin: admin} do
    announcement = create!(admin, %{title: "Draft"})

    for user <- [Factories.insert!(:creator), Factories.insert!(:member), nil] do
      assert %{allowed?: false, audience: nil, published: nil} =
               composing(user, %{announcement: announcement})
    end
  end

  test "offers every kind, priority and audience, with Publish as the only button", %{
    admin: admin
  } do
    assert %{form: form} = draft(admin)

    assert %{
             kinds: [release_notes: "Release notes"],
             priorities: [normal: "Normal", high: "High"],
             audiences: [group: "Group", people: "Specific people"],
             publish_button: "Publish",
             priority_hint: "High puts its To-do first in people's lists."
           } = form

    refute Map.has_key?(form, :save_button)
    refute Map.has_key?(form, :cancel_button)
  end

  describe "a draft" do
    setup do
      set_feature_flag(:panl_post_launch, true)

      publisher = Factories.insert!(:creator, %{email: "anna@example.org"})
      Factories.insert!(:license, %{user: publisher, license: :publish})
      payer = Factories.insert!(:creator, %{email: "bram@example.org"})
      Factories.insert!(:license, %{user: payer, license: :pay_in})

      %{publisher: publisher, payer: payer}
    end

    test "has the group of all creators unless another was saved", %{admin: admin} do
      assert %{audience: %{choice: :group, recipient_count: 2}, published: nil} = draft(admin)
    end

    test "opens with its own group", %{admin: admin} do
      announcement = create!(admin, %{title: "Draft", audience_filters: [:publish]})

      assert %{audience: %{choice: :group, recipient_count: 1, group: %{filter_labels: labels}}} =
               composing(admin, %{announcement: announcement})

      assert Enum.map(labels, &{&1.id, &1.active}) == [publish: true, pay_in: false]
    end

    test "opens with its own people", %{admin: admin, payer: payer} do
      announcement =
        create!(admin, %{title: "Draft", audience: :people, audience_user_ids: [payer.id]})

      assert %{audience: %{choice: :people, recipient_count: 1, group: nil, people: people}} =
               composing(admin, %{announcement: announcement})

      assert Enum.map(people.people, & &1.id) == [payer.id]
    end

    test "counts every creator with a confirmed account, in one sentence", %{admin: admin} do
      assert %{audience: %{recipient_count: 2, summary: "2 creators will receive this."}} =
               draft(admin)
    end

    test "counts one creator in the singular", %{admin: admin} do
      assert %{audience: %{summary: "1 creator will receive this."}} =
               draft(admin, %{audience_filters: [:publish]})
    end

    test "says when nobody is in the group", %{admin: admin} do
      assert %{audience: %{recipient_count: 0, summary: "No creators are in this group."}} =
               draft(admin, %{audience_filters: [:publish, :pay_in]})
    end

    test "offers Publish license and Pay-in license, not Creator, Affiliate or Pool", %{
      admin: admin
    } do
      assert %{audience: %{group: %{filter_labels: labels, creators_label: "Creators"}}} =
               draft(admin, %{audience_filters: [:publish]})

      assert Enum.map(labels, &{&1.id, &1.value, &1.active}) == [
               {:publish, "Publish license", true},
               {:pay_in, "Pay-in license", false}
             ]
    end

    test "offers no Pay-in without :panl_post_launch", %{admin: admin} do
      set_feature_flag(:panl_post_launch, false)

      assert %{audience: %{group: %{filter_labels: labels}}} = draft(admin)
      assert Enum.map(labels, & &1.id) == [:publish]
    end

    test "lists the people added and offers the other creators to add", %{
      admin: admin,
      publisher: publisher,
      payer: payer
    } do
      assert %{audience: %{group: nil, people: people, recipient_count: 1, summary: summary}} =
               draft(admin, %{audience: :people, audience_user_ids: [payer.id]})

      assert %{people: [%{id: payer_id}], users: users} = people
      assert payer_id == payer.id
      assert Enum.map(users, & &1.id) == [publisher.id]
      assert summary == "1 person will receive this."
    end

    test "never lists or offers a non-creator or a deactivated account", %{admin: admin} do
      member = Factories.insert!(:member)
      gone = Factories.insert!(:creator, %{confirmed_at: nil})

      assert %{audience: %{people: %{people: [], users: users}, recipient_count: 0}} =
               draft(admin, %{audience: :people, audience_user_ids: [member.id, gone.id]})

      refute Enum.any?(users, &(&1.id in [member.id, gone.id]))
    end

    test "says who to add when nobody was added", %{admin: admin} do
      assert %{audience: %{summary: "Add the people who should receive this."}} =
               draft(admin, %{audience: :people, audience_user_ids: []})
    end

    test "shows why Publish found nobody", %{admin: admin} do
      assert %{audience: %{error: "Add at least one person."}} =
               draft(admin, %{audience_error: "Add at least one person."})
    end

    test "says a save was refused", %{admin: admin} do
      assert %{audience: %{notice: notice}} =
               draft(admin, %{compose_notice: :already_published})

      assert notice ==
               "This announcement was published in the meantime, so your changes were not saved."
    end

    test "is in Dutch for a Dutch admin", %{admin: admin} do
      Gettext.put_locale(MicaWeb.Gettext, "nl")
      on_exit(fn -> Gettext.put_locale(MicaWeb.Gettext, "en") end)

      assert %{audience: %{summary: "2 creators ontvangen dit."}, heading: "Aankondiging"} =
               draft(admin)
    end
  end

  describe "a published announcement" do
    setup do
      %{creators: [Factories.insert!(:creator), Factories.insert!(:creator)]}
    end

    test "has no audience to choose and says what changes do", %{admin: admin} do
      assert %{audience: nil, published: %{text: text, notice: nil}} =
               composing(admin, %{announcement: published!(admin)})

      assert text ==
               "This announcement is published. Changes show to its recipients right away; " <>
                 "it isn't sent again. Its recipients can't change."
    end

    test "offers Send email and says it wasn't emailed yet", %{admin: admin} do
      assert %{
               published: %{
                 email_button: %{action: %{event: "send_email"}, face: %{label: "Send email"}},
                 last_emailed: "Not emailed yet"
               }
             } = composing(admin, %{announcement: published!(admin)})
    end

    test "says when it was last emailed and to how many, in the admin's timezone", %{
      admin: admin
    } do
      announcement = %{
        published!(admin)
        | last_emailed_at: ~U[2026-12-09 20:30:00Z],
          last_emailed_count: 527
      }

      assert %{published: %{last_emailed: "Last emailed 9 Dec, 21:30 to 527 people"}} =
               composing(admin, %{announcement: announcement, timezone: "Europe/Amsterdam"})

      assert %{published: %{last_emailed: "Last emailed 9 Dec, 20:30 to 1 person"}} =
               composing(admin, %{
                 announcement: %{announcement | last_emailed_count: 1},
                 timezone: "Etc/UTC"
               })
    end

    test "says a save was refused because it changed since it was opened", %{admin: admin} do
      assert %{published: %{notice: notice}} =
               composing(admin, %{
                 announcement: published!(admin),
                 compose_notice: :changed_since_loaded
               })

      assert notice ==
               "This announcement was changed in the meantime, so your changes were not saved. " <>
                 "Reload the page to see the latest version."
    end
  end
end
