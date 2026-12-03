defmodule Mica.Repo.Migrations.CascadeUserDeletes do
  use Ecto.Migration

  # Lets a user be deleted (GDPR opt-out). Rows that only belong to the user go
  # with them. Financial records stay for the bookkeeping and lose their user;
  # consent signatures stay too, so a signed revision stays locked.
  def change do
    delete_with_user(:user_features, :user_id, on_delete: :nothing)
    delete_with_user(:lab_reservations, :user_id, on_delete: :nothing)
    delete_with_user(:org_users, :user_id, on_delete: :nothing)
    delete_with_user(:data_donation_user_data, :user_id, on_delete: :nothing)
    delete_with_user(:zircon_screening_session, :user_id, on_delete: :nothing)
    delete_with_user(:notify_event, :subject_user_id, on_delete: :nilify_all)

    alter table(:consent_signatures) do
      modify(:user_id, references(:users, on_delete: :nilify_all),
        from: references(:users, on_delete: :nothing)
      )
    end

    detach_from_user(:transactions, on_delete: :nothing)
    detach_from_user(:fund_payouts, on_delete: :restrict)
    detach_from_user(:fund_donations, on_delete: :restrict)
  end

  defp delete_with_user(table, column, on_delete: from) do
    alter table(table) do
      modify(column, references(:users, on_delete: :delete_all),
        from: references(:users, on_delete: from)
      )
    end
  end

  defp detach_from_user(table, on_delete: from) do
    alter table(table) do
      modify(:user_id, references(:users, on_delete: :nilify_all),
        null: true,
        from: {references(:users, on_delete: from), null: false}
      )
    end
  end
end
