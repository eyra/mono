defmodule Mica.Repo.Migrations.AddDeletedAtToUsers do
  use Ecto.Migration

  # Set when an account is deleted (`Systems.Account.Deletion`): the user row stays,
  # anonymised, so what still points at it keeps working.
  def change do
    alter table(:users) do
      add(:deleted_at, :naive_datetime)
    end
  end
end
