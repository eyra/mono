defmodule Mica.Repo.Migrations.AddAudienceToAnnouncements do
  use Ecto.Migration

  # The audience an admin chose, stored with the announcement so a draft opens
  # with it again. Drafts saved before this column existed never stored an
  # audience (the old search field lived only in the open form), so they get
  # the default: the group of all creators. Published announcements keep their
  # recipients in `recipient_ids`; these columns don't change who received them.
  #
  # Email is sent on its own now: `last_emailed_at` and `last_emailed_count`
  # record the last time and to how many people. Announcements emailed before
  # (high priority, at publication) have none recorded.
  def change do
    alter table(:announcement) do
      add(:audience, :string, null: false, default: "group")
      add(:audience_filters, {:array, :string}, null: false, default: [])
      add(:audience_user_ids, {:array, :bigint}, null: false, default: [])
      add(:last_emailed_at, :utc_datetime)
      add(:last_emailed_count, :integer)
    end

    create(
      constraint(:announcement, :audience_must_be_valid, check: "audience IN ('group', 'people')")
    )
  end
end
