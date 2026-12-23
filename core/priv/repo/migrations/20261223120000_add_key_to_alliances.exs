defmodule Mica.Repo.Migrations.AddKeyToAlliances do
  use Ecto.Migration

  # The name a template's Library block knows an Alliance by, the same in every
  # environment (`Systems.Alliance.Public.library_item/3`). Nullable: an Alliance without
  # one is offered by no block.
  def change do
    alter table(:alliances) do
      add(:key, :string)
    end

    create(unique_index(:alliances, [:key]))
  end
end
