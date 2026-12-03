defmodule Mica.Repo.Migrations.CascadeUserDeletes do
  use Ecto.Migration

  # Lets a user be deleted (GDPR opt-out). Rows that only belong to the user go
  # with them. Financial records stay for the bookkeeping and lose their user;
  # consent signatures stay too, so a signed revision stays locked.

  # {table, column, on delete before}
  @deleted_with_user [
    {:user_features, :user_id, :nothing},
    {:lab_reservations, :user_id, :nothing},
    {:org_users, :user_id, :nothing},
    {:data_donation_user_data, :user_id, :nothing},
    {:zircon_screening_session, :user_id, :nothing},
    {:notify_event, :subject_user_id, :nilify_all}
  ]

  # {table, on delete before}; user_id was required in each
  @detached_money [
    {:transactions, :nothing},
    {:fund_payouts, :restrict},
    {:fund_donations, :restrict}
  ]

  def up do
    lock_timeout()

    for {table, column, on_delete} <- @deleted_with_user do
      alter table(table) do
        modify(column, references(:users, on_delete: :delete_all),
          from: references(:users, on_delete: on_delete)
        )
      end
    end

    alter table(:consent_signatures) do
      modify(:user_id, references(:users, on_delete: :nilify_all),
        from: references(:users, on_delete: :nothing)
      )
    end

    for {table, on_delete} <- @detached_money do
      alter table(table) do
        modify(:user_id, references(:users, on_delete: :nilify_all),
          null: true,
          from: references(:users, on_delete: on_delete)
        )
      end
    end
  end

  def down do
    lock_timeout()

    for {table, column, on_delete} <- @deleted_with_user do
      alter table(table) do
        modify(column, references(:users, on_delete: on_delete),
          from: references(:users, on_delete: :delete_all)
        )
      end
    end

    alter table(:consent_signatures) do
      modify(:user_id, references(:users, on_delete: :nothing),
        from: references(:users, on_delete: :nilify_all)
      )
    end

    for {table, on_delete} <- @detached_money do
      alter table(table) do
        modify(:user_id, references(:users, on_delete: on_delete),
          null: false,
          from: references(:users, on_delete: :nilify_all)
        )
      end
    end
  end

  # Every step takes an ACCESS EXCLUSIVE lock on its table and on users; fail
  # rather than queue behind a long transaction and stall sign-ins.
  defp lock_timeout, do: execute("SET LOCAL lock_timeout = '5s'")
end
