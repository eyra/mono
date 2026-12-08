defmodule Next.Systems.Account.Auth.MemberTest do
  @moduledoc """
  A sign-in through a panel finds the member by `sub`, never by email (panel contract §2,
  `Systems.Account.Auth.authenticate_member/2`), here through Centerdata's sign-in.
  """
  use Mica.DataCase, async: true

  alias Mica.Factories
  alias Systems.Account
  alias Systems.Account.Auth
  alias Systems.Account.Auth.Centerdata

  defp userinfo(sub, email),
    do: %{"sub" => sub, "email" => email, "email_verified" => true}

  defp sign_in(sub, email), do: Auth.authenticate_member(Centerdata, userinfo(sub, email))

  defp satellites_of(%Account.User{id: user_id}),
    do: Repo.all(from(s in Centerdata.UserModel, where: s.user_id == ^user_id))

  test "gives a new member an account of their own at <name>+<sub>@<domain>" do
    assert {:ok, %{user: user, first_time?: true}} = sign_in("12345", "jan@example.nl")

    assert user.email == "jan+12345@example.nl"
    assert %NaiveDateTime{} = user.confirmed_at
    assert [%Centerdata.UserModel{sub: "12345", email: "jan@example.nl"}] = satellites_of(user)
  end

  test "gives two members who share an email an account each" do
    {:ok, %{user: first}} = sign_in("111", "family@example.nl")
    {:ok, %{user: second}} = sign_in("222", "family@example.nl")

    refute first.id == second.id
    assert first.email == "family+111@example.nl"
    assert second.email == "family+222@example.nl"
  end

  test "signs a member in to the account their sub belongs to, also after another member with the same email" do
    {:ok, %{user: first}} = sign_in("111", "family@example.nl")
    {:ok, _second} = sign_in("222", "family@example.nl")

    assert {:ok, %{user: %{id: id}, first_time?: false}} = sign_in("111", "family@example.nl")
    assert id == first.id
    assert [%Centerdata.UserModel{sub: "111"}] = satellites_of(first)
  end

  # An account from before Next derived addresses: its email is Centerdata's email as it was
  defp plain_member(sub, email, satellite_email) do
    user = Factories.insert!(:member, %{email: email})
    Repo.insert!(%Centerdata.UserModel{user: user, sub: sub, email: satellite_email})
    user
  end

  test "keeps the plain email of an account from before Next derived addresses while the panel's email is the same" do
    user = plain_member("777", "panel@example.nl", "panel@example.nl")

    assert {:ok, %{user: %{id: id}, first_time?: false}} = sign_in("777", "panel@example.nl")
    assert id == user.id
    assert Repo.reload!(user).email == "panel@example.nl"
  end

  test "moves the plain email of an account from before Next derived addresses when the panel changes it" do
    user = plain_member("777", "panel@example.nl", "panel@example.nl")

    assert {:ok, %{user: %{id: id}, first_time?: false}} = sign_in("777", "new@example.nl")
    assert id == user.id
    assert Repo.reload!(user).email == "new+777@example.nl"
    assert [%Centerdata.UserModel{email: "new@example.nl"}] = satellites_of(user)
  end

  test "moves a plain email whose change a sign-in before this release already took into the satellite" do
    user = plain_member("777", "panel@example.nl", "new@example.nl")

    assert {:ok, _} = sign_in("777", "new@example.nl")
    assert Repo.reload!(user).email == "new+777@example.nl"
  end

  test "gives a member an import enrolled their address at their first sign-in, in the same account" do
    {:ok, %{user: enrolled, created?: true}} = Auth.enroll_member(:centerdata, "555")
    assert Auth.enrolled_address?(enrolled.email)

    assert {:ok, %{user: user, first_time?: true}} = sign_in("555", "jan@example.nl")

    assert user.id == enrolled.id
    assert user.email == "jan+555@example.nl"
    assert %NaiveDateTime{} = user.confirmed_at
    assert [%Centerdata.UserModel{sub: "555", email: "jan@example.nl"}] = satellites_of(user)

    assert {:ok, %{user: %{email: "jan+555@example.nl"}, first_time?: false}} =
             sign_in("555", "jan@example.nl")
  end

  test "moves a member's address when the panel changes their email, in the same account" do
    {:ok, %{user: first}} = sign_in("111", "jan@example.nl")

    assert {:ok, %{user: user, first_time?: false}} = sign_in("111", "piet@other.nl")

    assert user.id == first.id
    assert Repo.reload!(first).email == "piet+111@other.nl"
    assert [%Centerdata.UserModel{email: "piet@other.nl"}] = satellites_of(first)
  end

  test "keeps a member's address when the panel's email differs only in letter case" do
    {:ok, %{user: first}} = sign_in("111", "jan@example.nl")

    assert {:ok, _} = sign_in("111", "Jan@Example.nl")

    assert Repo.reload!(first).email == "jan+111@example.nl"
  end

  test "refuses a sign-in when another account holds the member's new address, and changes nothing" do
    {:ok, %{user: first}} = sign_in("111", "jan@example.nl")
    Factories.insert!(:member, %{email: "piet+111@other.nl"})

    assert {:error, :address_taken} = sign_in("111", "piet@other.nl")

    assert Repo.reload!(first).email == "jan+111@example.nl"
    assert [%Centerdata.UserModel{email: "jan@example.nl"}] = satellites_of(first)
  end

  test "refuses an enrolled member's first sign-in when another account holds their address" do
    {:ok, %{user: enrolled}} = Auth.enroll_member(:centerdata, "555")
    Factories.insert!(:member, %{email: "jan+555@example.nl"})

    assert {:error, :address_taken} = sign_in("555", "jan@example.nl")
    assert Repo.reload!(enrolled).email == enrolled.email
    assert [%Centerdata.UserModel{email: nil}] = satellites_of(enrolled)
  end

  test "enrolls a sub once, and returns the account a sub already has as it is" do
    {:ok, %{user: first}} = sign_in("12345", "jan@example.nl")

    assert {:ok, %{user: user, created?: false}} = Auth.enroll_member(:centerdata, "12345")
    assert user.id == first.id
    assert Repo.reload!(user).email == "jan+12345@example.nl"
    assert {:error, :invalid_sub} = Auth.enroll_member(:centerdata, "12 345")
  end

  test "never links a member to an account found by their email" do
    researcher = Factories.insert!(:member, %{email: "jan@example.nl"})

    assert {:ok, %{user: user, first_time?: true}} = sign_in("12345", "jan@example.nl")

    refute user.id == researcher.id
    assert satellites_of(researcher) == []
  end

  test "refuses a new member whose address belongs to another account, and links nothing" do
    other = Factories.insert!(:member, %{email: "jan+12345@example.nl"})

    assert {:error, :address_taken} = sign_in("12345", "jan@example.nl")
    assert satellites_of(other) == []
    assert Repo.aggregate(Centerdata.UserModel, :count) == 0
  end

  test "refuses a sub with a space" do
    assert {:error, :invalid_sub} = sign_in("12 345", "jan@example.nl")
    assert Account.Public.get_user_by_email("jan+12 345@example.nl") == nil
  end

  test "refuses a sub with a '+'" do
    assert {:error, :invalid_sub} = sign_in("12+345", "jan@example.nl")
  end

  test "accepts a sub with '.', '_' and '-'" do
    assert {:ok, %{user: %{email: "jan+a.b_c-1@example.nl"}}} =
             sign_in("a.b_c-1", "jan@example.nl")
  end

  test "refuses a <name>+<sub> longer than 64 characters" do
    name = String.duplicate("n", 58)

    assert {:ok, _} = sign_in("12345", name <> "@example.nl")
    assert {:error, :invalid_sub} = sign_in("123456", name <> "@example.nl")
  end
end
