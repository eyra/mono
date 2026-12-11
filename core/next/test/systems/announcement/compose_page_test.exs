defmodule Next.Systems.Announcement.ComposePageTest do
  use NextWeb.ConnCase, async: false
  use NextWeb, :verified_routes
  use Mica.FeatureFlags.Test
  use Oban.Testing, repo: Mica.Repo

  import Ecto.Query, only: [from: 2]
  import Phoenix.LiveViewTest

  alias Mica.Repo
  alias Next.Systems.Announcement
  alias Next.Systems.Announcement.NextActions.ReadAnnouncement
  alias Systems.NextAction

  @text %{
    "title" => "March release",
    "summary" => "What changed",
    "announcement[body]_input" => "<div>Text</div>"
  }

  setup %{conn: conn} do
    set_feature_flag(:announcements, true)
    set_feature_flag(:panl_post_launch, true)
    {:ok, conn: conn, user: admin} = login_as_admin(%{conn: conn})
    %{conn: conn, admin: admin}
  end

  defp draft!(admin, attrs \\ %{}) do
    {:ok, announcement} = Announcement.Public.create_announcement(admin, attrs)
    announcement
  end

  defp written!(admin, attrs \\ %{}) do
    draft!(
      admin,
      Map.merge(
        %{title: "March release", summary: "What changed", body: "<div>Text</div>"},
        attrs
      )
    )
  end

  defp published!(admin, attrs \\ %{}) do
    {:ok, published} = admin |> written!(attrs) |> Announcement.Public.publish_announcement()
    assert :ok = perform_job(Announcement.DeliverJob, %{"announcement_id" => published.id})
    Announcement.Public.get_announcement!(published.id)
  end

  defp open(conn, %{id: id}) do
    {:ok, view, _html} = live(conn, ~p"/admin/announcement/#{id}")
    view
  end

  defp stored(%{id: id}), do: Announcement.Public.get_announcement!(id)

  # Sends the form's fields as the browser does on a change. The body comes
  # as its own key (`Frameworks.Pixel.Form.wysiwyg_area/1`).
  defp change(view, fields) do
    {body, fields} = Map.pop(fields, "announcement[body]_input")
    params = %{"announcement" => fields}
    params = if body, do: Map.put(params, "announcement[body]_input", body), else: params
    render_change(view, "change_announcement", params)
  end

  defp publish(view, fields \\ %{}) do
    {body, fields} = Map.pop(fields, "announcement[body]_input")
    params = %{"announcement" => fields, "publish" => "true"}
    params = if body, do: Map.put(params, "announcement[body]_input", body), else: params
    render_submit(view, "submit_announcement", params)
  end

  defp choose_audience(view, audience), do: change(view, %{"audience" => audience})

  defp find_person(view, email) do
    view
    |> form("#announcement_people_search_bar_form", %{query: email})
    |> render_change()
  end

  # The people editor tells the page with a message; render/1 waits for it.
  defp add_person(view, %{id: id, email: email}) do
    find_person(view, email)
    view |> element("[phx-click='add'][phx-value-item='#{id}']") |> render_click()
    render(view)
  end

  defp remove_person(view, %{id: id}) do
    view |> element("[phx-click='remove'][phx-value-item='#{id}']") |> render_click()
    render(view)
  end

  defp toggle_filter(view, filter) do
    render_click(view, "toggle_audience_filter", %{"filter" => filter})
  end

  defp summary_text(view) do
    view |> element("[data-testid='announcement-summary']") |> render()
  end

  defp field_error(view, field) do
    view |> element("#announcement_#{field}_error_space") |> render()
  end

  defp stored_recipient_ids(%{id: id}) do
    Repo.one!(from(a in Announcement.Model, where: a.id == ^id, select: a.recipient_ids))
  end

  defp sign_in(user) do
    {:ok, conn: conn, user: _user} = login(user, %{conn: NextWeb.ConnCase.build_conn()})
    conn
  end

  # Two orgs, so the Admin page does not redirect to the only one.
  defp make_org_admin(user) do
    for name <- ["first", "second"] do
      {:ok, %{org: org}} =
        Systems.Org.Public.create_node(["announcements", name], [{:en, name}], [{:en, name}])

      Mica.Authorization.assign_role(user, org, :owner)
    end
  end

  describe "a draft" do
    setup do
      publisher = Factories.insert!(:creator, %{email: "anna@example.org"})
      Factories.insert!(:license, %{user: publisher, license: :publish})
      %{publisher: publisher, bram: Factories.insert!(:creator, %{email: "bram@example.org"})}
    end

    test "has one heading, the form, the audience and Publish as its only button", %{
      conn: conn,
      admin: admin
    } do
      view = open(conn, draft!(admin))

      refute render(view) =~ "New announcement"
      refute render(view) =~ "Edit announcement"
      assert has_element?(view, "[data-testid='announcement-form']")
      assert has_element?(view, "[data-testid='announcement-audience']")
      assert has_element?(view, "button[data-testid='publish-announcement-button']")
      refute has_element?(view, "[data-testid='save-announcement-button']")
      refute has_element?(view, "[data-testid='cancel-announcement-button']")
      refute has_element?(view, "[data-testid='copy-announcement-button']")
      refute has_element?(view, "[data-testid='send-email-button']")
    end

    test "saves every change at once", %{conn: conn, admin: admin} do
      draft = draft!(admin)
      view = open(conn, draft)

      change(view, Map.put(@text, "priority", "high"))

      assert %{
               title: "March release",
               summary: "What changed",
               body: "<div>Text</div>",
               priority: :high,
               published_at: nil
             } = stored(draft)
    end

    test "a change that leaves out a field keeps that field", %{conn: conn, admin: admin} do
      draft = written!(admin)
      view = open(conn, draft)

      change(view, %{"title" => "April release"})

      assert %{title: "April release", summary: "What changed", body: "<div>Text</div>"} =
               stored(draft)
    end

    test "stores the body cleaned, with every link opening in a new tab", %{
      conn: conn,
      admin: admin
    } do
      draft = draft!(admin)
      view = open(conn, draft)

      change(view, %{
        "announcement[body]_input" =>
          ~s|<div onclick="x()">See <a href="https://eyra.co" target="_self">the notes</a><script>x()</script></div>|
      })

      assert stored(draft).body ==
               ~s(<div>See <a href="https://eyra.co" target="_blank">the notes</a></div>)
    end

    test "a title over 255 characters is refused below the field", %{conn: conn, admin: admin} do
      draft = written!(admin)
      view = open(conn, draft)

      change(view, %{"title" => String.duplicate("x", 256)})

      assert field_error(view, "title") =~ "should be at most 255 character(s)"
      assert %{title: "March release"} = stored(draft)
    end

    test "saves the chosen group at once and opens with it again", %{conn: conn, admin: admin} do
      draft = draft!(admin)
      view = open(conn, draft)

      toggle_filter(view, "publish")

      assert %{audience: :group, audience_filters: [:publish]} = stored(draft)

      view = open(conn, draft)
      assert has_element?(view, "input#announcement_audience_group[checked]")
      assert has_element?(view, "[data-testid='audience-filter-publish'] .bg-primary")
      assert summary_text(view) =~ "1 creator will receive this."
    end

    test "saves the people added at once and opens with them again", %{
      conn: conn,
      admin: admin,
      bram: bram
    } do
      draft = draft!(admin)
      view = open(conn, draft)

      choose_audience(view, "people")
      add_person(view, bram)

      assert %{audience: :people, audience_user_ids: [bram_id]} = stored(draft)
      assert bram_id == bram.id

      view = open(conn, draft)
      assert has_element?(view, "input#announcement_audience_people[checked]")
      assert has_element?(view, "[data-testid='announcement-people']", "bram@example.org")
      assert summary_text(view) =~ "1 person will receive this."
    end

    test "a draft saved before audiences were kept opens with all creators", %{
      conn: conn,
      admin: admin
    } do
      view = open(conn, written!(admin))

      assert has_element?(view, "input#announcement_audience_group[checked]")
      refute has_element?(view, "[data-testid='audience-filter-publish'] .bg-primary")
      assert has_element?(view, "[data-testid='audience-filter-publish']", "Publish license")
      refute has_element?(view, "input[name='query']")
      assert summary_text(view) =~ "2 creators will receive this."
    end

    test "the participant filters can't be chosen", %{conn: conn, admin: admin} do
      view = open(conn, draft!(admin))

      refute has_element?(view, "[data-testid='audience-filter-affiliate']")
      toggle_filter(view, "affiliate")

      assert summary_text(view) =~ "2 creators will receive this."
    end

    test "a second page doesn't undo a change saved in a first page", %{
      conn: conn,
      admin: admin
    } do
      draft = written!(admin)
      first = open(conn, draft)
      second = open(conn, draft)

      change(first, %{"title" => "First"})
      change(second, %{"title" => "Second"})

      assert %{title: "First"} = stored(draft)

      assert has_element?(
               second,
               "[data-testid='announcement-compose-notice']",
               "This announcement was changed in the meantime"
             )
    end

    test "events change nothing once the flag is off", %{conn: conn, admin: admin} do
      draft = written!(admin)
      view = open(conn, draft)
      set_feature_flag(:announcements, false)

      change(view, %{"title" => "Changed"})
      toggle_filter(view, "publish")
      publish(view)

      assert %{title: "March release", audience_filters: [], published_at: nil} = stored(draft)
    end
  end

  describe "Publish" do
    setup do
      publisher = Factories.insert!(:creator, %{email: "anna@example.org"})
      Factories.insert!(:license, %{user: publisher, license: :publish})
      payer = Factories.insert!(:creator, %{email: "bram@example.org"})
      Factories.insert!(:license, %{user: payer, license: :pay_in})

      %{
        publisher: publisher,
        payer: payer,
        member: Factories.insert!(:member, %{email: "dirk@example.org"})
      }
    end

    test "publishes to the chosen group and shows the published announcement", %{
      conn: conn,
      admin: admin,
      payer: payer
    } do
      draft = draft!(admin)
      view = open(conn, draft)
      toggle_filter(view, "pay_in")

      publish(view, Map.put(@text, "priority", "high"))

      assert %{published_at: %DateTime{}, title: "March release"} = stored(draft)
      assert stored_recipient_ids(draft) == [payer.id]
      assert_enqueued(worker: Announcement.DeliverJob, args: %{"announcement_id" => draft.id})
      assert all_enqueued(worker: Systems.Email.Dispatcher) == []

      assert has_element?(view, "[data-testid='announcement-published-notice']")
      assert has_element?(view, "[data-testid='send-email-button']", "Send email")
      refute has_element?(view, "[data-testid='publish-announcement-button']")
    end

    test "publishes to exactly the people listed", %{conn: conn, admin: admin, payer: payer} do
      draft = written!(admin)
      view = open(conn, draft)
      choose_audience(view, "people")
      add_person(view, payer)

      publish(view)

      assert %{published_at: %DateTime{}} = stored(draft)
      assert stored_recipient_ids(draft) == [payer.id]
    end

    test "with an empty title, summary and text, says so below each and publishes nothing", %{
      conn: conn,
      admin: admin
    } do
      draft = draft!(admin)
      view = open(conn, draft)

      publish(view)

      for field <- ["title", "summary", "body"] do
        assert field_error(view, field) =~ "be empty."
      end

      assert %{published_at: nil} = stored(draft)
      refute_enqueued(worker: Announcement.DeliverJob)
      refute has_element?(view, "[data-testid='announcement-audience-error']")
    end

    test "says only what is still empty", %{conn: conn, admin: admin} do
      view = open(conn, draft!(admin))

      publish(view, Map.delete(@text, "summary"))

      refute field_error(view, "title") =~ "be empty"
      assert field_error(view, "summary") =~ "be empty."
    end

    test "without anyone on the list, says so below the people and publishes nothing", %{
      conn: conn,
      admin: admin,
      payer: payer
    } do
      draft = written!(admin)
      view = open(conn, draft)
      choose_audience(view, "people")

      publish(view)

      assert has_element?(
               view,
               "[data-testid='announcement-audience-error']",
               "Add at least one person."
             )

      assert %{published_at: nil} = stored(draft)

      add_person(view, payer)
      refute has_element?(view, "[data-testid='announcement-audience-error']")
    end

    test "with nobody in the group, says so and publishes nothing", %{conn: conn, admin: admin} do
      draft = written!(admin)
      view = open(conn, draft)
      toggle_filter(view, "publish")
      toggle_filter(view, "pay_in")

      publish(view)

      assert has_element?(
               view,
               "[data-testid='announcement-audience-error']",
               "Choose another group or specific people."
             )

      assert %{published_at: nil} = stored(draft)
    end

    test "the browser can't choose the recipients", %{
      conn: conn,
      admin: admin,
      publisher: publisher,
      member: member
    } do
      draft = written!(admin)
      view = open(conn, draft)
      toggle_filter(view, "publish")

      publish(view, %{
        "recipient_ids" => [member.id],
        "published_at" => "2020-01-01",
        "audience" => "people",
        "audience_user_ids" => [to_string(member.id)]
      })

      assert stored_recipient_ids(draft) == [publisher.id]
    end

    test "a refused save publishes nothing", %{conn: conn, admin: admin} do
      draft = written!(admin)
      view = open(conn, draft)

      publish(view, %{"title" => String.duplicate("x", 256)})

      assert %{published_at: nil, title: "March release"} = stored(draft)
      assert field_error(view, "title") =~ "should be at most 255 character(s)"
      refute_enqueued(worker: Announcement.DeliverJob)
    end

    test "Enter in a field only saves", %{conn: conn, admin: admin} do
      draft = written!(admin)
      view = open(conn, draft)

      render_submit(view, "submit_announcement", %{"announcement" => %{"title" => "Saved"}})

      assert %{title: "Saved", published_at: nil} = stored(draft)
    end

    test "a page opened before it was published elsewhere publishes nothing again", %{
      conn: conn,
      admin: admin
    } do
      draft = written!(admin)
      view = open(conn, draft)
      {:ok, _} = Announcement.Public.publish_announcement(draft)

      publish(view, %{"title" => "Changed after publish"})

      assert %{title: "March release"} = stored(draft)
      assert [_] = all_enqueued(worker: Announcement.DeliverJob)

      assert has_element?(
               view,
               "[data-testid='announcement-compose-notice']",
               "published in the meantime"
             )
    end
  end

  describe "specific people" do
    setup do
      %{
        anna: Factories.insert!(:creator, %{email: "anna@example.org"}),
        bram: Factories.insert!(:creator, %{email: "bram@example.org"}),
        carla: Factories.insert!(:creator, %{email: "carla@example.org", confirmed_at: nil}),
        dirk: Factories.insert!(:member, %{email: "dirk@example.org"})
      }
    end

    test "shows who to add instead of the group", %{conn: conn, admin: admin} do
      view = open(conn, draft!(admin))

      choose_audience(view, "people")

      assert has_element?(view, "input#announcement_audience_people[checked]")
      refute has_element?(view, "[data-testid='audience-filter-publish']")
      assert has_element?(view, "[data-testid='announcement-people']", "Who do you want to add?")
      assert summary_text(view) =~ "Add the people who should receive this."
    end

    test "lists each person added, with the count", %{
      conn: conn,
      admin: admin,
      anna: anna,
      bram: bram
    } do
      view = open(conn, draft!(admin))
      choose_audience(view, "people")

      add_person(view, anna)
      assert has_element?(view, "[data-testid='announcement-people']", "anna@example.org")
      assert summary_text(view) =~ "1 person will receive this."

      add_person(view, bram)
      assert has_element?(view, "[data-testid='announcement-people']", "bram@example.org")
      assert summary_text(view) =~ "2 people will receive this."
    end

    test "a person can be removed from the list", %{
      conn: conn,
      admin: admin,
      anna: anna,
      bram: bram
    } do
      draft = draft!(admin)
      view = open(conn, draft)
      choose_audience(view, "people")
      add_person(view, anna)
      add_person(view, bram)

      remove_person(view, anna)

      refute has_element?(view, "[data-testid='announcement-people']", "anna@example.org")
      assert has_element?(view, "[data-testid='announcement-people']", "bram@example.org")
      assert summary_text(view) =~ "1 person will receive this."
      assert stored(draft).audience_user_ids == [bram.id]
    end

    test "the admin removes themselves without a project confirmation", %{
      conn: conn,
      admin: admin
    } do
      admin = Repo.update!(Ecto.Changeset.change(admin, creator: true))
      view = open(conn, draft!(admin))
      choose_audience(view, "people")
      add_person(view, admin)

      html = remove_person(view, admin)

      refute html =~ "remove yourself"
      assert summary_text(view) =~ "Add the people who should receive this."
    end

    test "finds no participant or deactivated account", %{
      conn: conn,
      admin: admin,
      carla: carla,
      dirk: dirk
    } do
      view = open(conn, draft!(admin))
      choose_audience(view, "people")

      for %{id: id, email: email} <- [carla, dirk] do
        find_person(view, email)

        refute has_element?(view, "[phx-click='add'][phx-value-item='#{id}']")
        assert has_element?(view, "[data-testid='announcement-people']", "No one found")
      end
    end
  end

  describe "a published announcement" do
    setup do
      %{creators: [Factories.insert!(:creator), Factories.insert!(:creator)]}
    end

    test "opens with every field to change, the audience included, and Send email", %{
      conn: conn,
      admin: admin
    } do
      view = open(conn, published!(admin))

      html = view |> element("[data-testid='announcement-form']") |> render()
      assert html =~ ~s(value="March release")
      assert html =~ ~s(name="announcement[kind]")
      assert html =~ ~s(name="announcement[priority]")
      assert html =~ ~s(name="announcement[audience]")

      assert has_element?(view, "[data-testid='announcement-audience']")
      refute has_element?(view, "[data-testid='publish-announcement-button']")
      assert has_element?(view, "[data-testid='send-email-button']", "Send email")
      assert has_element?(view, "[data-testid='announcement-last-emailed']", "Not emailed yet")
    end

    test "a person added after publishing gets the To-do at once", %{
      conn: conn,
      admin: admin,
      creators: [first, second]
    } do
      published = published!(admin, %{audience: :people, audience_user_ids: [first.id]})
      view = open(conn, published)

      add_person(view, second)

      assert Repo.get_by(NextAction.Model,
               user_id: second.id,
               key: ReadAnnouncement.key(published.id)
             )

      assert summary_text(view) =~ "2 people will receive this."
    end

    test "removing the last person says so and keeps the recipients", %{
      conn: conn,
      admin: admin,
      creators: [first, _second]
    } do
      published = published!(admin, %{audience: :people, audience_user_ids: [first.id]})
      view = open(conn, published)

      remove_person(view, first)

      assert has_element?(
               view,
               "[data-testid='announcement-audience-error']",
               "Add at least one person."
             )

      assert stored_recipient_ids(published) == [first.id]
    end

    test "a change is saved at once and sends nothing again", %{conn: conn, admin: admin} do
      published = published!(admin)
      enqueued = all_enqueued()
      view = open(conn, published)

      change(view, %{"title" => "March release, corrected"})

      assert %{title: "March release, corrected", published_at: published_at} = stored(published)
      assert published_at == published.published_at
      assert all_enqueued() == enqueued
    end

    test "a new priority moves the recipients' To-dos", %{
      conn: conn,
      admin: admin,
      creators: [creator | _]
    } do
      published = published!(admin)
      view = open(conn, published)

      change(view, %{"priority" => "high"})

      assert %{priority: :high} = stored(published)

      assert %NextAction.Model{priority: :high} =
               Repo.get_by!(NextAction.Model,
                 user_id: creator.id,
                 key: ReadAnnouncement.key(published.id)
               )
    end

    test "can't lose its title: says so below the field and keeps it", %{
      conn: conn,
      admin: admin
    } do
      published = published!(admin)
      view = open(conn, published)

      change(view, %{"title" => ""})

      assert field_error(view, "title") =~ "be empty."
      assert %{title: "March release"} = stored(published)
    end

    test "Send email emails its recipients and says when, and can be used again", %{
      conn: conn,
      admin: admin
    } do
      published = published!(admin)
      view = open(conn, published)

      view |> element("[data-testid='send-email-button']") |> render_click()

      assert %{last_emailed_at: %DateTime{}, last_emailed_count: 2} = stored(published)
      assert [_] = all_enqueued(worker: Systems.Email.Dispatcher)

      assert has_element?(
               view,
               "[data-testid='announcement-last-emailed']",
               "Last emailed"
             )

      assert view |> element("[data-testid='announcement-last-emailed']") |> render() =~
               "to 2 people"

      view |> element("[data-testid='send-email-button']") |> render_click()
      assert [_, _] = all_enqueued(worker: Systems.Email.Dispatcher)
    end

    test "Send email does nothing once the flag is off", %{conn: conn, admin: admin} do
      published = published!(admin)
      view = open(conn, published)
      set_feature_flag(:announcements, false)

      render_click(view, "send_email", %{})

      assert %{last_emailed_at: nil} = stored(published)
    end
  end

  describe "access" do
    test "is not found while the flag is off", %{conn: conn, admin: admin} do
      %{id: id} = draft!(admin)
      set_feature_flag(:announcements, false)

      assert_error_sent(404, fn -> get(conn, ~p"/admin/announcement/#{id}") end)
    end

    test "is not found for an announcement that doesn't exist", %{conn: conn} do
      for id <- ["0", "latest", "-1", "new"] do
        assert_error_sent(404, fn -> get(conn, "/admin/announcement/#{id}") end)
      end
    end

    test "is not found for an id too big for the database", %{conn: conn} do
      assert_error_sent(404, fn -> get(conn, "/admin/announcement/9223372036854775808") end)
      assert_error_sent(404, fn -> get(conn, "/admin/announcement/99999999999999999999") end)
    end

    for role <- [:creator, :member] do
      test "is refused to a #{role}", %{admin: admin} do
        %{id: id} = draft!(admin)
        conn = sign_in(Factories.insert!(unquote(role)))

        assert {:error, {:redirect, %{to: "/access_denied"}}} =
                 live(conn, ~p"/admin/announcement/#{id}")
      end
    end

    test "is refused to an org admin", %{admin: admin} do
      %{id: id} = draft!(admin)
      user = Factories.insert!(:member)
      make_org_admin(user)
      conn = sign_in(user)

      assert_error_sent(403, fn -> get(conn, ~p"/admin/announcement/#{id}") end)
    end

    test "asks a signed-out visitor to sign in", %{admin: admin} do
      %{id: id} = draft!(admin)

      conn = get(NextWeb.ConnCase.build_conn(), ~p"/admin/announcement/#{id}")

      assert redirected_to(conn) == Mica.SaaS.module().sign_in_page()
    end
  end
end
