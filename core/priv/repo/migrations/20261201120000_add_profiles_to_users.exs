defmodule Mica.Repo.Migrations.AddProfilesToUsers do
  use Ecto.Migration

  # The names of the user's profiles, which the SaaS adds (at a provider sign-in, for
  # example) and reads to choose what a page shows. Mica stores them only.
  def change do
    alter table(:users) do
      add(:profiles, {:array, :string}, null: false, default: [])
    end
  end
end
