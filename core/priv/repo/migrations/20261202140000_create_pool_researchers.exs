defmodule Mica.Repo.Migrations.CreatePoolResearchers do
  use Ecto.Migration

  # The :beneficiary role on the pool's auth node is the place on the pool's
  # researcher list. A row in pool_researchers records who invited the researcher
  # and, once removed, who removed them and when.
  #
  # Rolling back drops pool_researchers: who invited and removed each researcher
  # is lost, and migrating up again doesn't bring it back. The :beneficiary roles,
  # the places on the lists themselves, stay.
  def change do
    create table(:pool_researchers) do
      add(:pool_id, references(:pools, on_delete: :delete_all), null: false)
      add(:user_id, references(:users, on_delete: :delete_all), null: false)
      add(:invited_by_id, references(:users, on_delete: :nilify_all))
      add(:removed_at, :utc_datetime)
      add(:removed_by_id, references(:users, on_delete: :nilify_all))

      timestamps()
    end

    create(
      index(:pool_researchers, [:pool_id, :user_id],
        unique: true,
        where: "removed_at IS NULL",
        name: :pool_researchers_current_index
      )
    )

    create(index(:pool_researchers, [:user_id]))
  end
end
