defmodule Mica.Repo.Migrations.AddSignInMethodToUsersTokens do
  use Ecto.Migration

  # The identity provider that started a session (for example "centerdata"), on its
  # session token, so it survives a remember-me restore; empty for other sign-ins.
  def change do
    alter table(:users_tokens) do
      add(:sign_in_method, :string)
    end
  end
end
