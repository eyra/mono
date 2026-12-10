defmodule Mica.GiveCreatorsATransitionPublishLicenseTest do
  # Every creator who could publish before licenses keeps Publish for 90 days, also
  # when a database upgrades from before licenses straight past the drop of
  # `verified_at`. The users are written with both migrations rolled back,
  # `verified_at` set in SQL as the schema no longer has it, then migrated in order,
  # inside the test's transaction.
  use Mica.DataCase, async: false

  alias Mica.Repo
  alias Systems.License

  # Run in the order of their versions, as on a real upgrade: the drop must come
  # after the transition, which reads the column.
  @migrations [
    {Mica.Repo.Migrations.GiveCreatorsATransitionPublishLicense,
     "give_creators_a_transition_publish_license"},
    {Mica.Repo.Migrations.DropUsersVerifiedAt, "drop_users_verified_at"}
  ]

  setup_all do
    for {module, name} <- @migrations, not Code.ensure_loaded?(module) do
      Code.compile_file(file(name))
    end

    :ok
  end

  setup do
    for {module, version} <- migrations() |> Enum.reverse() do
      :ok = Ecto.Migrator.down(Repo, version, module, log: false, migration_lock: false)
    end

    :ok
  end

  defp migrate do
    for {module, version} <- migrations() do
      :ok = Ecto.Migrator.up(Repo, version, module, log: false, migration_lock: false)
    end
  end

  defp migrations do
    @migrations
    |> Enum.map(fn {module, name} -> {module, version(name)} end)
    |> Enum.sort_by(fn {_, version} -> version end)
  end

  defp file(name), do: "priv/repo/migrations/*_#{name}.exs" |> Path.wildcard() |> List.first()

  defp version(name),
    do: file(name) |> Path.basename() |> String.split("_") |> hd() |> String.to_integer()

  defp user!(attrs, verified?) do
    user = Factories.insert!(:member, attrs)

    if verified? do
      Repo.query!("UPDATE users SET verified_at = now() WHERE id = $1", [user.id])
    end

    user
  end

  test "a creator who could publish gets Publish until 90 days from now" do
    creator = user!(%{creator: true}, true)

    migrate()

    assert %License.Model{granted_by_id: nil, revoked_at: nil, valid_until: valid_until} =
             License.Public.get_current(creator, :publish)

    assert valid_until == Date.add(License.Public.today(), 90)
  end

  test "the creator can publish after the migration" do
    creator = user!(%{creator: true}, true)

    migrate()

    assert License.Public.active?(creator, :publish)
  end

  test "a creator support had unverified doesn't get Publish" do
    unverified = user!(%{creator: true}, false)

    migrate()

    refute License.Public.active?(unverified, :publish)
  end

  test "a member who isn't a creator doesn't get Publish" do
    member = user!(%{creator: false}, true)

    migrate()

    refute License.Public.active?(member, :publish)
  end

  test "nobody gets Pay-in" do
    creator = user!(%{creator: true}, true)

    migrate()

    refute License.Public.active?(creator, :pay_in)
  end
end
