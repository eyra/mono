defmodule NextWeb.Features.AnnouncementFullListTest do
  use NextWeb.FeatureCase
  use Mica.FeatureFlags.Test

  alias Next.Systems.Announcement

  setup do
    set_feature_flag(:announcements, true)
    set_feature_flag(:password_sign_in, true)
    :ok
  end

  @tag :feature
  feature "the section action opens all announcements without marking them read", %{
    session: session
  } do
    password = "AnnouncementFeature123!"
    user = Factories.insert!(:creator, %{hashed_password: Bcrypt.hash_pwd_salt(password)})
    author = Factories.insert!(:admin)

    announcements =
      for day <- 1..8 do
        published_at = DateTime.new!(Date.new!(2026, 10, day), ~T[09:00:00])
        receive_announcement(author, user, "Full list announcement #{day}", published_at)
      end

    oldest = hd(announcements)

    session =
      session
      |> sign_in(user, password)
      |> visit("/desktop")
      |> assert_connected("#desktop_section_announcements")
      |> assert_has(
        css("#desktop_section_announcements [data-testid=announcement-item]", count: 6)
      )
      |> refute_has(css("#announcement_item_#{oldest.id}"))
      |> execute_script(
        """
        const header = document.querySelector('#desktop_section_announcements [data-testid=section-header]');
        const action = header.querySelector('[data-testid=section-full-list]').getBoundingClientRect();
        const title = header.firstElementChild.getBoundingClientRect();
        return {gap: action.left - title.right, right: header.getBoundingClientRect().right - action.right};
        """,
        fn %{"gap" => gap, "right" => right} ->
          assert gap >= 0
          assert abs(right) < 2
        end
      )
      |> click(css("#desktop_section_announcements [data-testid=section-full-list]"))
      |> assert_connected("#announcements-list")
      |> assert_has(css("[data-testid=announcement-item]", count: 8))
      |> take_screenshot(name: "announcement-full-list")

    assert Announcement.Public.get_received(user, oldest.id).read_at == nil

    session
    |> click(css("#announcement_item_#{oldest.id}"))
    |> assert_connected("[data-testid=announcement-title]")
    |> assert_has(css("[data-testid=announcement-title]", text: oldest.title))

    assert %DateTime{} = Announcement.Public.get_received(user, oldest.id).read_at
  end

  # Basecamp todo 10587023478 (fixed in mono#2183): on the Desktop, cards in a
  # row with titles of different lengths had their summary and date on
  # different lines. Only a browser lays them out, so the markup test in
  # CardsTest can't see it.
  @tag :feature
  feature "cards in a row keep summary and date on the same lines, whatever the title length",
          %{session: session} do
    password = "AnnouncementFeature123!"
    user = Factories.insert!(:creator, %{hashed_password: Bcrypt.hash_pwd_salt(password)})
    author = Factories.insert!(:admin)

    titles = [
      "Short",
      "A title that is long enough to take two lines on a card",
      "A much longer title that keeps going for a while, so that on a card of this width it takes three or four lines"
    ]

    for {title, day} <- Enum.with_index(titles, 1) do
      published_at = DateTime.new!(Date.new!(2026, 10, day), ~T[09:00:00])
      receive_announcement(author, user, title, published_at)
    end

    session
    |> resize_window(1440, 900)
    |> sign_in(user, password)
    |> visit("/desktop")
    |> assert_connected("#desktop_section_announcements")
    |> assert_has(css("#desktop_section_announcements [data-testid=announcement-item]", count: 3))
    |> execute_script(
      """
      const items = Array.from(document.querySelectorAll('#desktop_section_announcements [data-testid=announcement-item]'));
      const top = (el) => Math.round(el.getBoundingClientRect().top);
      return items.map((item) => {
        const card = item.querySelector('[data-testid=announcement-card]');
        return {
          card: top(card),
          title_height: Math.round(card.firstElementChild.getBoundingClientRect().height),
          summary: top(card.querySelector('[data-testid=announcement-summary]')),
          date: top(card.querySelector('[data-testid=announcement-body]').lastElementChild)
        };
      });
      """,
      fn cards ->
        # One row of three cards whose titles take a different number of lines.
        assert [_] = cards |> Enum.map(& &1["card"]) |> Enum.uniq()
        assert 3 == cards |> Enum.map(& &1["title_height"]) |> Enum.uniq() |> length()

        assert [_] = cards |> Enum.map(& &1["summary"]) |> Enum.uniq()
        assert [_] = cards |> Enum.map(& &1["date"]) |> Enum.uniq()
      end
    )
  end

  defp receive_announcement(author, user, title, published_at) do
    {:ok, announcement} =
      Announcement.Public.create_announcement(author, %{
        kind: :release_notes,
        title: title,
        summary: "Announcement summary",
        body: "<div>Read this announcement.</div>"
      })

    announcement =
      announcement
      |> Ecto.Changeset.change(published_at: published_at)
      |> Repo.update!()

    %Announcement.RecipientModel{announcement_id: announcement.id, user_id: user.id}
    |> Announcement.RecipientModel.changeset(%{})
    |> Repo.insert!()

    announcement
  end
end
