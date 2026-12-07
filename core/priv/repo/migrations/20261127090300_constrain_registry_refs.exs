defmodule Mica.Repo.Migrations.ConstrainRegistryRefs do
  @moduledoc """
  code-registry, release 1: every tool ref and project item references something,
  one ref per tool, one item per target, and one storage item per project node.

  - `tool_refs_tool_required`, `project_items_item_required`: a type, and an id for
    every type except the reserved `none`. They replace the `must_have_at_least_one_*`
    checks, which never fire (`x <> NULL`), and let release 2 set NOT NULL without a
    scan. The trigger fills type and id before a check runs, so older code passes.
  - Unique `(tool_type, tool_id)` and `(item_type, item_id)`.
  - Unique `(node_id) WHERE item_type = 'storage_endpoint'`: a project's storage item
    is the storage-endpoint item of its node (mono#1984's "Data" item), with no
    name match. A project may have none.

  One transaction: a failure leaves nothing behind. The checks and indexes lock both
  tables until it commits, so the application and other writers must be stopped
  while it runs; the deploy doesn't stop them (`core/docs/code-registry/release-1.md`).
  """
  use Ecto.Migration

  def change do
    create(
      constraint(:tool_refs, :tool_refs_tool_required,
        check: "tool_type IS NOT NULL AND (tool_id IS NOT NULL OR tool_type = 'none')"
      )
    )

    create(
      constraint(:project_items, :project_items_item_required,
        check: "item_type IS NOT NULL AND (item_id IS NOT NULL OR item_type = 'none')"
      )
    )

    create(unique_index(:tool_refs, [:tool_type, :tool_id]))
    create(unique_index(:project_items, [:item_type, :item_id]))

    create(
      unique_index(:project_items, [:node_id],
        name: :project_items_storage_per_node_index,
        where: "item_type = 'storage_endpoint'"
      )
    )
  end
end
