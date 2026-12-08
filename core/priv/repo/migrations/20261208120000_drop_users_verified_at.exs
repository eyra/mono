defmodule Mica.Repo.Migrations.DropUsersVerifiedAt do
  use Ecto.Migration

  # Licenses replaced `verified_at` (`20261126120100_give_creators_a_transition_publish_license`,
  # live on production since milestone 38). Nothing reads the column any more.
  # Rolling back adds the column again, empty: the dates are gone.
  def change do
    alter table(:users) do
      remove(:verified_at, :naive_datetime)
    end
  end
end
