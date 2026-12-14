defmodule Systems.Account.Deletion do
  @moduledoc """
  Deletes an account by anonymising it, as the App Store, Google Play and the GDPR ask.
  The rules are all here, so a change in policy changes only this module.

  The user row stays, with `deleted_at` set and nothing that identifies the person
  (`Account.User.deleted_changeset/1`), so what points at it keeps working:

    * Removed: the profile and its photo, every session and token (open pages are
      disconnected), sign-in codes and sign-in links (Centerdata, SURFconext, Google,
      Apple, email, external, affiliate), panel enrolments and launches, To-dos,
      notification events about the user, helpdesk tickets, features, and creator
      memberships and licenses.
    * Kept, linked only to the anonymous user: crew membership with its participant id,
      task status, assignment participation and consent signatures, so research counts
      stay right; and rewards, payouts, money donations and bookings, which the law makes
      us keep.

  A user who owns a project, an organisation or a pool can't delete their account
  until they hand it over: its content would have no owner. Once the account is
  anonymised, an email to its former address confirms the deletion.
  """
  import Ecto.Query

  require Logger

  alias Ecto.Multi
  alias Mica.Repo
  alias Systems.Account
  alias Systems.Account.Auth
  alias Systems.Account.User
  alias Systems.Affiliate
  alias Systems.Alliance
  alias Systems.Assignment
  alias Systems.Content
  alias Systems.License
  alias Systems.NextAction
  alias Systems.Notify
  alias Systems.Org
  alias Systems.Pool
  alias Systems.Project
  alias Systems.Support

  @satellites [
    Auth.Apple.UserModel,
    Auth.Centerdata.UserModel,
    Auth.Email.UserModel,
    Auth.External.UserModel,
    Auth.Google.UserModel,
    Auth.Surfconext.UserModel
  ]

  @removed_with_user [
    Account.FeaturesModel,
    Affiliate.User,
    Alliance.LaunchModel,
    Assignment.PanelParticipantModel,
    License.Model,
    NextAction.Model,
    Org.MembershipModel,
    Org.UserAssociation,
    Pool.ResearcherModel,
    Support.TicketModel
  ]

  @spec delete(User.t()) :: {:ok, User.t()} | {:error, :owner}
  def delete(%User{deleted_at: deleted_at} = user) when not is_nil(deleted_at), do: {:ok, user}

  def delete(%User{} = user) do
    if owner?(user) do
      {:error, :owner}
    else
      anonymise(user)
    end
  end

  @doc "Whether the user owns a project, an organisation or a pool."
  def owner?(%User{id: user_id}) do
    [Project.Model, Org.NodeModel, Pool.Model]
    |> Enum.any?(fn schema ->
      from(entity in schema,
        join: role in Mica.Authorization.RoleAssignment,
        on: role.node_id == entity.auth_node_id,
        where: role.principal_id == ^user_id and role.role == :owner
      )
      |> Repo.exists?()
    end)
  end

  defp anonymise(%User{id: user_id, email: email} = user) do
    %{profile: profile} = Repo.preload(user, :profile)
    session_tokens = session_tokens(user_id)

    result =
      Multi.new()
      |> Multi.delete_all(:tokens, Account.UserTokenModel.user_and_contexts_query(user, :all))
      |> Multi.delete_all(
        :auth_codes,
        from(c in Account.AuthCodeModel, where: c.user_id == ^user_id or c.email == ^email)
      )
      |> Multi.delete_all(
        :notify_events,
        from(e in Notify.EventModel, where: e.subject_user_id == ^user_id)
      )
      |> delete_by_user(@satellites ++ @removed_with_user, user_id)
      |> clear_profile(profile)
      |> Multi.update(:user, User.deleted_changeset(user))
      |> Repo.commit()

    with {:ok, %{user: deleted}} <- result do
      Enum.each(session_tokens, &disconnect/1)
      # To the address the account had: `user` is the row before anonymising
      Account.UserNotifier.deliver_account_deleted(user)
      remove_photo(profile)
      {:ok, deleted}
    end
  end

  defp delete_by_user(multi, schemas, user_id) do
    Enum.reduce(schemas, multi, fn schema, multi ->
      Multi.delete_all(
        multi,
        {:delete, schema},
        from(row in schema, where: row.user_id == ^user_id)
      )
    end)
  end

  defp clear_profile(multi, nil), do: multi

  defp clear_profile(multi, %Account.UserProfileModel{} = profile) do
    Multi.update(
      multi,
      :profile,
      Ecto.Changeset.change(profile, fullname: nil, title: nil, photo_url: nil)
    )
  end

  defp session_tokens(user_id) do
    from(t in Account.UserTokenModel,
      where: t.user_id == ^user_id and t.context in ["session", "mobile_session"],
      select: t.token
    )
    |> Repo.all()
  end

  # As at a sign-out (`Account.UserAuth`): its open pages end
  defp disconnect(token) do
    Mica.SaaS.endpoint().broadcast(
      "users_sessions:#{Base.url_encode64(token)}",
      "disconnect",
      %{}
    )
  end

  defp remove_photo(%Account.UserProfileModel{photo_url: url}) when is_binary(url) do
    Content.Public.remove(url)
  rescue
    error -> Logger.error("Account deletion: could not remove the photo: #{inspect(error)}")
  end

  defp remove_photo(_profile), do: :ok
end
