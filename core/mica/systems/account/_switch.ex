defmodule Systems.Account.Switch do
  use Frameworks.Signal.Handler
  import Ecto.Changeset

  alias Systems.{
    NextAction,
    Org
  }

  alias Systems.Account
  alias Systems.Observatory

  alias Systems.Account.NextActions.{CompleteProfile, PromotePushStudent}

  @impl true
  def intercept({:user_profile, :updated}, %{
        user: user,
        user_changeset: user_changeset,
        profile_changeset: profile_changeset
      }) do
    required_fields =
      if user.creator do
        [:fullname, :title]
      else
        [:fullname]
      end

    user_valid? = validate_required(user_changeset, [:displayname]).valid?
    profile_valid? = validate_required(profile_changeset, required_fields).valid?

    if user_valid? && profile_valid? do
      NextAction.Public.clear_next_action(user, CompleteProfile)
    else
      NextAction.Public.create_next_action(user, CompleteProfile)
    end

    :ok
  end

  @impl true
  def intercept(:visited_pages_updated, %{user: user, visited_pages: visited_pages}) do
    visited_settings? = Enum.member?(visited_pages, "settings")

    if visited_settings? do
      NextAction.Public.clear_next_action(user, PromotePushStudent)
    end

    :ok
  end

  @impl true
  def intercept({:user, :created}, %{user: user}) do
    Account.UserNotifier.deliver_account_created(user)

    # Sync NextActions for org owners whose domains match this new user
    Org.Public.sync_next_actions_for_new_user(user)

    :ok
  end

  # For a SaaS to act on (such as giving a profile); Mica itself does nothing with it.
  @impl true
  def intercept({:user, :provider_signed_in}, _message), do: :ok

  # An OPP bank-account/merchant webhook reports a KYC change. Re-render the
  # participant's "Uitbetalingen" tab so the status badge flips without a reload.
  @impl true
  def intercept({:payment_kyc, :updated}, %{user_id: user_id}) do
    user = Account.Public.get_user!(user_id)
    Observatory.Public.dispatch(Account.PayoutsView, [user_id], %{model: user})
    :ok
  end
end
