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

  test "keeps the email of an account found by its sub, also a plain one" do
    user = Factories.insert!(:member, %{email: "panel@example.nl"})
    Repo.insert!(%Centerdata.UserModel{user: user, sub: "777", email: "panel@example.nl"})

    assert {:ok, %{user: %{id: id}, first_time?: false}} = sign_in("777", "new@example.nl")
    assert id == user.id
    assert Repo.reload!(user).email == "panel@example.nl"
    assert [%Centerdata.UserModel{email: "new@example.nl"}] = satellites_of(user)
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
