defmodule NextWeb.Features.AnnouncementPublishTest do
  @moduledoc """
  An admin publishes an announcement to their own account and reads it, in the
  browser: it shows on their Desktop with the Unread label, and after opening it
  the label is gone. Each step has its LiveView test (ComposePageTest,
  PublishTest, DesktopSectionTest); this is the one walk through all of them.
  Copy as new has its own test (AdminViewTest).
  """
  use NextWeb.FeatureCase
  use Mica.FeatureFlags.Test

  alias Next.Systems.Announcement

  setup do
    set_feature_flag(:announcements, true)
    set_feature_flag(:password_sign_in, true)
    :ok
  end

  @tag :feature
  feature "an admin publishes to their own account; unread on the Desktop until opened", %{
    session: session
  } do
    password = "AnnouncementFeature123!"

    admin =
      Factories.insert!(:creator, %{
        email: "admin1@example.org",
        hashed_password: Bcrypt.hash_pwd_salt(password)
      })

    {:ok, %{id: id}} =
      Announcement.Public.create_announcement(admin, %{
        title: "To myself",
        summary: "Only I get this",
        body: "<div>Read this announcement.</div>",
        audience: :people,
        audience_user_ids: [admin.id]
      })

    item = "#desktop_section_announcements #announcement_item_#{id}"
    unread = "#{item} [data-testid=announcement-unread]"

    session =
      session
      |> sign_in(admin, password)
      |> visit("/admin/announcement/#{id}")
      |> assert_connected("[data-testid=publish-announcement-button]")
      |> click(css("[data-testid=publish-announcement-button]"))
      |> assert_has(css("[data-testid=announcement-published-notice]"))

    # Publish queues the delivery (Announcement.DeliverJob); deliver it now.
    {:ok, 1} = Announcement.Public.deliver_announcement(id)

    session
    |> visit("/desktop")
    |> assert_connected(item)
    |> assert_has(css(unread, visible: true, text: "Unread"))
    |> click(css(item))
    |> assert_connected("[data-testid=announcement-title]")
    |> visit("/desktop")
    |> assert_connected("#{item}[data-unread=false]")
    |> assert_has(css(unread, visible: false))
  end
end
