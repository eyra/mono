defmodule Systems.Account.Auth.Email do
  @moduledoc """
  Email-first signup identity provider.

  Creates a provisional Account.User (no password, not confirmed) plus a
  satellite `Systems.Account.Auth.Email.UserModel` record with the UserCheck validation
  result. Mirrors the Systems.Account.Auth.Google / Systems.Account.Auth.Apple / Surfconext pattern.

  The satellite row persists as a historical breadcrumb even after the user
  activates their account via another identity provider or by setting a
  password.

  ## Usage

      case Systems.Account.Auth.Email.register("user@example.com") do
        {:ok, user} -> # Account.User created + satellite stored
        {:error, :already_registered} -> # email exists in users table
        {:error, :disposable} -> # rejected by policy
        {:error, :invalid_format} -> # not a valid email
      end
  """

  require Logger

  import Ecto.Query, only: [from: 2]

  alias Systems.Account.User
  alias Mica.Repo
  alias Ecto.Multi
  alias Frameworks.UserCheck
  alias Frameworks.Signal
  alias Systems.Fund

  @doc """
  Registers a user via email-first signup.

  1. Validates email format
  2. Checks uniqueness (returns `{:error, :already_registered}` if taken)
  3. Calls UserCheck for validation (fails open on timeout/error)
  4. Applies rejection policy
  5. Creates Account.User + Systems.Account.Auth.Email.UserModel in a single transaction

  ## Options

    * `:policy` - rejection policy module (default: `Systems.Account.Auth.Email.DefaultRejectionPolicy`)
  """
  def register(email, opts \\ []) when is_binary(email) do
    policy = Keyword.get(opts, :policy, Systems.Account.Auth.Email.DefaultRejectionPolicy)

    with :ok <- validate_format(email),
         :ok <- check_uniqueness(email),
         {:ok, validation_attrs} <- validate_email(email, policy) do
      create_user_with_satellite(email, validation_attrs)
    end
  end

  @doc """
  Links a real email to an existing user (e.g. one created via Systems.Account.Auth.External
  with a synthetic email).

  1. Validates email format
  2. Checks uniqueness
  3. Calls UserCheck for validation (fails open on timeout/error)
  4. Applies rejection policy
  5. Updates user email + creates Systems.Account.Auth.Email.UserModel satellite

  ## Options

    * `:policy` - rejection policy module (default: `Systems.Account.Auth.Email.DefaultRejectionPolicy`)
  """
  def link(%User{} = user, email, opts \\ []) when is_binary(email) do
    policy = Keyword.get(opts, :policy, Systems.Account.Auth.Email.DefaultRejectionPolicy)

    with :ok <- validate_format(email),
         :ok <- check_uniqueness(email),
         {:ok, validation_attrs} <- validate_email(email, policy) do
      link_email_to_user(user, email, validation_attrs)
    end
  end

  @doc """
  Returns true if the user is currently in a provisional state:
  no real password set and not confirmed.
  """
  def provisional?(%User{confirmed_at: nil, hashed_password: hashed_password})
      when hashed_password in [nil, "no-password-set"],
      do: true

  def provisional?(%User{}), do: false

  @doc """
  Returns the Systems.Account.Auth.Email.UserModel satellite for a given user, or nil.
  """
  def get_by_user(%User{id: user_id}) do
    Repo.get_by(Systems.Account.Auth.Email.UserModel, user_id: user_id)
  end

  @doc """
  Hard-deletes the user. The database deletes the rows that belong to the user
  (such as this satellite) and detaches their financial records (pay-ins,
  payouts, donations) and consent signatures, which stay. Use for GDPR opt-out
  requests.

  Refuses with `{:error, :money_in_flight}` or `{:error, :open_rewards}` while
  deleting the user would strand money (`Fund.Public.deletion_blocker/1`). The
  user row stays locked from the check to the delete, so no payout, donation or
  reward can start for them in between.
  """
  def opt_out(%User{id: user_id} = user) do
    Multi.new()
    |> Multi.one(:locked_user, from(u in User, where: u.id == ^user_id, lock: "FOR UPDATE"))
    |> Multi.run(:deletable, fn _, _ -> deletable(user) end)
    |> Multi.delete(:user, user)
    |> Repo.commit()
    |> case do
      {:ok, %{user: user}} -> {:ok, user}
      {:error, _step, reason, _changes} -> {:error, reason}
    end
  end

  defp deletable(%User{} = user) do
    case Fund.Public.deletion_blocker(user) do
      nil -> {:ok, user}
      reason -> {:error, reason}
    end
  end

  defp validate_format(email) do
    if User.valid_email?(email), do: :ok, else: {:error, :invalid_format}
  end

  defp check_uniqueness(email) do
    if Repo.get_by(User, email: email) do
      {:error, :already_registered}
    else
      :ok
    end
  end

  defp validate_email(email, policy) do
    case UserCheck.check_email(email) do
      {:ok, result} ->
        case policy.reject?(result) do
          :ok ->
            {:ok, validation_attrs(result)}

          {:error, _reason} = error ->
            error
        end

      {:error, reason} ->
        Logger.warning(
          "[Systems.Account.Auth.Email] UserCheck failed (failing open): #{inspect(reason)}"
        )

        {:ok, unvalidated_attrs()}
    end
  end

  defp validation_attrs(%UserCheck.ResultModel{raw: raw} = _result) do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
    %{validation_data: raw, validated_at: now}
  end

  defp unvalidated_attrs do
    %{validation_data: nil, validated_at: nil}
  end

  defp link_email_to_user(%User{id: user_id} = user, email, validation_attrs) do
    email_changeset = User.email_changeset(user, %{email: email})

    Multi.new()
    |> Multi.update(:user, email_changeset)
    |> Multi.insert(:email_sign_up_user, fn _changes ->
      %Systems.Account.Auth.Email.UserModel{user_id: user_id}
      |> Systems.Account.Auth.Email.UserModel.changeset(validation_attrs)
    end)
    |> Repo.commit()
    |> case do
      {:ok, %{user: user}} ->
        {:ok, user}

      {:error, :user, changeset, _} ->
        {:error, changeset}

      {:error, :email_sign_up_user, changeset, _} ->
        {:error, changeset}
    end
  end

  defp create_user_with_satellite(email, validation_attrs) do
    user_changeset = User.sso_changeset(%User{}, %{email: email, creator: false})

    Multi.new()
    |> Multi.insert(:user, user_changeset)
    |> Multi.insert(:email_sign_up_user, fn %{user: user} ->
      %Systems.Account.Auth.Email.UserModel{user_id: user.id}
      |> Systems.Account.Auth.Email.UserModel.changeset(validation_attrs)
    end)
    |> Repo.commit()
    |> case do
      {:ok, %{user: user}} ->
        Signal.Public.dispatch!({:user, :created}, %{user: user})
        {:ok, user}

      {:error, :user, changeset, _} ->
        {:error, changeset}

      {:error, :email_sign_up_user, changeset, _} ->
        {:error, changeset}
    end
  end
end
