defmodule MicaSaas.Systems.Account.DeletionTest do
  use Mica.DataCase
  use Bamboo.Test

  alias Mica.Factories
  alias Systems.Account
  alias Systems.Account.Auth
  alias Systems.Crew

  defp participant do
    Factories.insert!(:member, %{
      email: "pat-#{System.unique_integer([:positive])}@example.org",
      displayname: "Pat",
      profiles: ["liss"]
    })
  end

  test "anonymises the account: no personal data, no sessions, no sign-in links" do
    %{email: email} = user = participant()
    token = Account.Public.generate_user_session_token(user)
    Factories.insert!(:google_user, %{user: user, sub: "g-#{user.id}", email: email})

    assert {:ok, deleted} = Account.Public.delete_account(user)

    assert %Account.User{displayname: nil, profiles: [], creator: false, confirmed_at: nil} =
             deleted

    assert deleted.deleted_at
    assert deleted.email =~ ~r/^deleted-.+@deleted\.invalid$/
    assert %{fullname: nil, title: nil, photo_url: nil} = Account.Public.get_profile(deleted)
    assert Account.Public.get_user_by_session_token(token) == nil
    assert Account.Public.get_user_by_email(email) == nil
    refute Repo.get_by(Auth.Google.UserModel, user_id: user.id)
    assert_email_delivered_with(to: [{nil, email}], subject: "Your account is deleted")
  end

  test "keeps the participation, linked to the anonymous user, and still finds it by id" do
    user = participant()
    crew = Factories.insert!(:crew)
    member = Factories.insert!(:crew_member, %{user: user, crew: crew})

    {:ok, _deleted} = Account.Public.delete_account(user)

    assert %Crew.MemberModel{user_id: user_id} = Repo.reload!(member)
    assert user_id == user.id
    assert Account.Public.get_user!(user.id).deleted_at
    refute Enum.any?(Account.Public.list_users(), &(&1.id == user.id))
  end

  test "a user who owns a project can't delete their account, and nothing changes" do
    user = participant()

    Factories.insert!(:project, %{
      name: "Owned",
      auth_node:
        Factories.build(:auth_node, %{role_assignments: [Factories.build(:owner, %{user: user})]})
    })

    assert {:error, :owner} = Account.Public.delete_account(user)
    assert %Account.User{deleted_at: nil, displayname: "Pat"} = Repo.reload!(user)
  end

  test "a participant whose crew task makes them its owner can still delete" do
    user = participant()

    Factories.insert!(:crew, %{
      auth_node:
        Factories.build(:auth_node, %{role_assignments: [Factories.build(:owner, %{user: user})]})
    })

    assert {:ok, %Account.User{deleted_at: deleted_at}} = Account.Public.delete_account(user)
    assert deleted_at
  end

  test "deleting a deleted account again changes nothing" do
    {:ok, deleted} = Account.Public.delete_account(participant())

    assert {:ok, ^deleted} = Account.Public.delete_account(deleted)
  end
end
