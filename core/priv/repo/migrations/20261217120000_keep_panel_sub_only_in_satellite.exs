defmodule Mica.Repo.Migrations.KeepPanelSubOnlyInSatellite do
  use Ecto.Migration

  # A panel member's `sub` lives only in the satellite of the panel's sign-in
  # (`centerdata_user`); `Account.Auth.member_sub/1` derives it from there.
  #
  # - A panel import's `label` and `deactivated_at` move to the participant's crew member, and
  #   `assignment_panel_participants` goes, with its copy of the sub (`enrolled_sub`).
  # - `alliance_launches` drops its copy of the sub: a result is checked against the
  #   satellite of the Alliance's sign-in.
  # - A user has at most one satellite of the panel's sign-in, so one sub.
  #
  # The migration stops, changing nothing, when a copy differs from the sub of a satellite the
  # user still has: that would be a second sub for one member. A copy for a user whose
  # satellite is gone (removed by a sign-in through another provider) is dropped like the
  # others: the sub is then nowhere, as after the satellite's removal from now on.
  #
  # Rolling back re-creates both columns from the satellite: `enrolled_sub` for every crew
  # member of an assignment with a satellite, and `alliance_launches.sub` nullable, for
  # launches at an Alliance whose sign-in is Centerdata.
  def up do
    alter table(:crew_members) do
      add(:label, :text)
      add(:deactivated_at, :utc_datetime)
    end

    execute("""
    DO $$
    DECLARE
      participants integer;
      launches integer;
    BEGIN
      SELECT count(*) INTO participants
      FROM assignment_panel_participants AS p
      JOIN centerdata_user AS s ON s.user_id = p.user_id
      WHERE p.enrolled_sub IS NOT NULL AND s.sub <> p.enrolled_sub;

      SELECT count(*) INTO launches
      FROM alliance_launches AS l
      JOIN alliances AS a ON a.id = l.alliance_id
      JOIN centerdata_user AS s ON s.user_id = l.user_id
      WHERE a.identity_provider = 'centerdata' AND s.sub <> l.sub;

      IF participants > 0 OR launches > 0 THEN
        RAISE EXCEPTION
          'sub copies differ from the satellite: % panel participants, % launches',
          participants, launches;
      END IF;
    END
    $$
    """)

    execute("""
    UPDATE crew_members AS m
    SET label = p.label, deactivated_at = p.deactivated_at
    FROM assignment_panel_participants AS p
    JOIN assignments AS a ON a.id = p.assignment_id
    WHERE m.crew_id = a.crew_id AND m.user_id = p.user_id
    """)

    drop(table(:assignment_panel_participants))

    alter table(:alliance_launches) do
      remove(:sub)
    end

    create(unique_index(:centerdata_user, [:user_id]))
  end

  def down do
    drop(unique_index(:centerdata_user, [:user_id]))

    alter table(:alliance_launches) do
      add(:sub, :string)
    end

    execute("""
    UPDATE alliance_launches AS l
    SET sub = s.sub
    FROM alliances AS a, centerdata_user AS s
    WHERE a.id = l.alliance_id AND a.identity_provider = 'centerdata' AND s.user_id = l.user_id
    """)

    create table(:assignment_panel_participants) do
      add(:assignment_id, references(:assignments, on_delete: :delete_all), null: false)
      add(:user_id, references(:users, on_delete: :delete_all), null: false)
      add(:label, :text)
      add(:deactivated_at, :utc_datetime)
      add(:enrolled_sub, :string)

      timestamps()
    end

    create(unique_index(:assignment_panel_participants, [:assignment_id, :user_id]))
    create(index(:assignment_panel_participants, [:user_id]))

    execute("""
    INSERT INTO assignment_panel_participants
      (assignment_id, user_id, label, deactivated_at, enrolled_sub, inserted_at, updated_at)
    SELECT a.id, m.user_id, m.label, m.deactivated_at, s.sub, m.inserted_at, m.updated_at
    FROM crew_members AS m
    JOIN assignments AS a ON a.crew_id = m.crew_id
    LEFT JOIN centerdata_user AS s ON s.user_id = m.user_id
    WHERE m.label IS NOT NULL OR m.deactivated_at IS NOT NULL OR s.sub IS NOT NULL
    """)

    alter table(:crew_members) do
      remove(:label)
      remove(:deactivated_at)
    end
  end
end
