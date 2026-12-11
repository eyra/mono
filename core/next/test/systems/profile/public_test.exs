defmodule Next.Systems.Profile.PublicTest do
  @moduledoc "Who gets a profile by the domain of their email address, and what an admin may give."
  use Mica.DataCase

  alias Mica.Factories
  alias Next.Systems.Profile
  alias Systems.Account
  alias Systems.Account.Auth

  defp profiles(user), do: Account.Public.get_user!(user.id).profiles

  test "a new account with an @eyra.co address gets the eyra profile, any case; another domain none" do
    for {sub, email, profiles} <- [
          {"surf-1", "Tester@Eyra.co", ["eyra"]},
          {"surf-2", "someone@uva.nl", []},
          {"surf-3", "someone@sub.eyra.co", []}
        ] do
      userinfo = %{"sub" => sub, "email" => email, "given_name" => "Someone"}
      {:ok, %{user: user}} = Auth.authenticate(Auth.Surfconext, userinfo)

      assert profiles(user) == profiles, email
    end
  end

  test "the seeds give the eyra profile to existing @eyra.co accounts, once" do
    eyra = Factories.insert!(:member, %{email: "staff@EYRA.co"})
    lookalike = Factories.insert!(:member, %{email: "staff@noteyra.co"})
    Account.Public.add_profile(eyra, "liss")

    for _ <- 1..2, do: :ok = Profile.System.seeds(:test)

    assert profiles(eyra) == ["liss", "eyra"]
    assert profiles(lookalike) == []
  end

  test "put gives and takes a known profile, and refuses another name" do
    user = Factories.insert!(:member)

    assert :ok = Profile.Public.put(user, "eyra", true)
    assert profiles(user) == ["eyra"]
    assert :ok = Profile.Public.put(user, "eyra", false)
    assert {:error, :unknown_profile} = Profile.Public.put(user, "admin", true)
    assert profiles(user) == []
  end
end
