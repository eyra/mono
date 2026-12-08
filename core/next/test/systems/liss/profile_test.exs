defmodule Next.Systems.Liss.ProfileTest do
  @moduledoc "Who gets the `liss` profile: a user signing in through Centerdata, then and later."
  use Mica.DataCase

  alias Mica.Factories
  alias Next.Systems.Liss
  alias Systems.Account
  alias Systems.Account.Auth

  @userinfo %{"sub" => "liss-1", "email" => "member@lisspanel.nl", "email_verified" => true}

  defp liss?(user), do: Liss.Public.member?(Account.Public.get_user!(user.id))

  test "signing in through Centerdata gives the liss profile, and later sign-ins keep it once" do
    {:ok, %{user: user}} = Auth.authenticate(Auth.Centerdata, @userinfo)
    assert liss?(user)

    {:ok, _} = Auth.authenticate(Auth.Centerdata, @userinfo)
    assert Account.Public.get_user!(user.id).profiles == ["liss"]
  end

  test "an existing user who links Centerdata gets the profile" do
    user = Factories.insert!(:member, %{email: "member@lisspanel.nl"})
    refute liss?(user)

    {:ok, _} = Auth.authenticate(Auth.Centerdata, @userinfo)
    assert liss?(user)
  end

  test "signing in through another provider gives no profile" do
    userinfo = %{"sub" => "surf-1", "email" => "someone@uva.nl", "given_name" => "Someone"}

    {:ok, %{user: user}} = Auth.authenticate(Auth.Surfconext, userinfo)
    refute liss?(user)
  end

  test "the seeds give the profile to users who signed in through Centerdata before it existed" do
    centerdata = Factories.insert!(:member)
    other = Factories.insert!(:member)
    {:ok, _} = Auth.Centerdata.attach(centerdata, Map.put(@userinfo, "email", centerdata.email))
    refute liss?(centerdata)

    for _ <- 1..2, do: :ok = Liss.System.seeds(:test)

    assert Account.Public.get_user!(centerdata.id).profiles == ["liss"]
    refute liss?(other)
  end
end
