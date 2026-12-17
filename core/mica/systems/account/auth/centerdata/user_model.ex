defmodule Systems.Account.Auth.Centerdata.UserModel do
  use Ecto.Schema
  import Ecto.Changeset

  schema "centerdata_user" do
    belongs_to(:user, Systems.Account.User)
    field(:email, :string)
    field(:sub, :string)
    field(:userinfo, :map, default: %{})
    timestamps()
  end

  def changeset(%__MODULE__{} = identity, userinfo) do
    identity
    |> cast(%{email: userinfo["email"], sub: userinfo["sub"], userinfo: userinfo}, [
      :email,
      :sub,
      :userinfo
    ])
    # No email for a member a panel's import enrolled before their first sign-in
    |> validate_required([:sub])
    |> unique_constraint(:sub)
    |> unique_constraint(:user_id)
  end
end
