defmodule Next.Systems.Profile.PublicTest do
  @moduledoc "Who gets a profile by the domain of their email address."
  use Mica.DataCase

  alias Mica.Factories
  alias Next.Systems.Account.OtpSignin
  alias Next.Systems.Profile
  alias Systems.Account
  alias Systems.Account.Auth

  defp profiles(user), do: Account.Public.get_user!(user.id).profiles

  test "a sign-up with a code gives an @eyra.co address the eyra profile; another domain none" do
    for {email, profiles} <- [{"Tester@Eyra.co", ["eyra"]}, {"someone@uva.nl", []}] do
      {:ok, user, true} = OtpSignin.resolve_user(nil, %{email: email})

      assert profiles(user) == profiles, email
    end
  end

  test "a provisional account that links an @eyra.co address with a code gets the eyra profile" do
    provisional =
      Factories.insert!(:member, %{
        email: "synth-#{System.unique_integer([:positive])}@example.com",
        hashed_password: "no-password-set",
        confirmed_at: nil
      })

    {:ok, user, false} = OtpSignin.resolve_user(provisional, %{email: "linked@eyra.co"})

    assert user.id == provisional.id
    assert profiles(user) == ["eyra"]
  end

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
end
