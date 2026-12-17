defmodule Systems.Account.Auth do
  import Ecto.Query

  @moduledoc """
  Orchestrates federated authentication against an external Identity
  Provider (IdP).

  An IdP — SURFconext, Google, … — proves the user owns an email address
  and hands back a payload of proprietary fields ("userinfo"). Each IdP
  is represented in code by a *provider module* that implements the
  `Systems.Account.Auth.Provider` behaviour. A provider owns:

    * the satellite Ecto schema for that IdP (a row per linked identity)
    * the IdP-specific shape of `userinfo`

  This module owns the flow that is identical across every IdP:

    1. Translate `userinfo` into a normalized Account.User attrs map via
       the provider's `user_attrs/1`.
    2. Locate (or create) the Eyra Account.User by `:email`.
    3. Attach a new satellite row if the user has none, or refresh the
       existing one.

  Plugs/controllers call `authenticate/2` and react to the
  `{:ok, %{user: ..., first_time?: ...}}` result.
  """

  alias Mica.Repo
  alias Ecto.Multi
  alias Frameworks.Signal
  alias Systems.Account
  alias Systems.Account.Auth.Methods
  alias Systems.Account.User

  @typedoc "Normalized Account.User attrs returned by `c:Provider.user_attrs/1`."
  @type user_attrs :: %{required(:email) => String.t(), optional(atom()) => any()}

  @typedoc "Result of a successful federated authentication."
  @type result :: %{user: User.t(), first_time?: boolean()}

  @doc """
  Authenticate a federated sign-in.

  On success returns `{:ok, %{user: user, first_time?: bool}}`. The
  `first_time?` flag is `true` iff the Account.User was just created
  during this call; callers use it to choose between the
  post-registration landing (e.g. onboarding) and the regular
  post-signin destination.

  `register_overrides` is merged into the provider's `user_attrs/1`
  output before registering a brand-new Account.User. Used for
  situational data the IdP itself doesn't carry — for example, Google
  sign-in passes `%{creator: creator?}` because the same Google
  identity can be a researcher or a participant depending on which
  signup flow they came from. Has no effect when the user already
  exists.
  """
  @spec authenticate(
          provider :: module(),
          userinfo :: map(),
          register_overrides :: map()
        ) :: {:ok, result()} | {:error, Ecto.Changeset.t()}
  def authenticate(provider, userinfo, register_overrides \\ %{})
      when is_atom(provider) and is_map(userinfo) and is_map(register_overrides) do
    attrs = provider.user_attrs(userinfo) |> Map.merge(register_overrides)

    with {:ok, user, first_time?} <- find_or_register(attrs),
         {:ok, _satellite} <- upsert_satellite(provider, user, userinfo) do
      {:ok, %{user: user, first_time?: first_time?}}
    end
  end

  @doc """
  Authenticates a sign-in through a panel, by the panel contract
  (`core/docs/architecture/panels/contract.md`, §2): the member is found by the `sub` of the
  panel's sign-in, never by email, since several members may share one address, such as a
  family.

  - A member the panel's `sub` already belongs to signs in to that account. Their address
    follows the panel's email: an account whose email is the panel's email or
    `<name>+<sub>@<domain>` from it keeps it, and any other moves to
    `<name>+<sub>@<domain>` of the panel's current email. Next gives such an account no
    other email: before it derived addresses, it took the panel's email as it was. So an
    account with neither is one whose panel email changed since Next set its address, also
    when the satellite already holds the new email. A panel's import may have enrolled them
    before they ever signed in (`enroll_member/2`): their first sign-in replaces the
    import's placeholder with `<name>+<sub>@<domain>`. Both are refused as below when
    another account holds that address.
  - A new member gets an account of their own, with the address `<name>+<sub>@<domain>`:
    unique in Next and, at most providers, still delivered to the shared inbox.
  - A `sub` with anything but letters, digits, `.`, `_` and `-`, or a `<name>+<sub>` longer
    than 64 characters, is refused (`{:error, :invalid_sub}`).
  - When the `<name>+<sub>` address belongs to another account, the sign-in is refused
    (`{:error, :address_taken}`) and nothing is linked: anyone can sign up with that
    address, since its confirmation lands in the shared inbox.

  The provider implements `get_user_by_sub/1`.
  """
  @spec authenticate_member(provider :: module(), userinfo :: map()) ::
          {:ok, result()} | {:error, Ecto.Changeset.t() | :invalid_sub | :address_taken}
  def authenticate_member(provider, %{"sub" => sub, "email" => email} = userinfo)
      when is_atom(provider) and is_binary(sub) and is_binary(email) do
    case provider.get_user_by_sub(sub) do
      %User{} = user ->
        sign_in_member(provider, user, userinfo)

      nil ->
        with {:ok, address} <- member_address(email, sub),
             do: register_member(provider, userinfo, address)
    end
  end

  defp sign_in_member(provider, %User{email: current} = user, %{"sub" => sub} = userinfo) do
    cond do
      enrolled_address?(current) ->
        with {:ok, address} <- member_address(userinfo["email"], sub),
             do: claim_enrolled_member(provider, user, userinfo, address)

      not panel_address?(current, userinfo["email"], sub) ->
        with {:ok, address} <- member_address(userinfo["email"], sub),
             do: move_member_address(provider, user, userinfo, address)

      true ->
        with {:ok, _satellite} <- upsert_satellite(provider, user, userinfo) do
          {:ok, %{user: user, first_time?: false}}
        end
    end
  end

  # Whether the account's email follows the panel's current email: that email itself (an
  # account from before Next derived addresses) or `<name>+<sub>@<domain>` from it
  defp panel_address?(current, email, sub) do
    case member_address(email, sub) do
      {:ok, derived} -> same_address?(current, derived) or same_address?(current, email)
      {:error, _} -> same_address?(current, email)
    end
  end

  defp same_address?(email, other), do: String.downcase(email) == String.downcase(other)

  @doc """
  Enrolls a panel's member by the `sub` of the panel's sign-in (`method`, such as
  `:centerdata`), before they ever sign in: a panel's CSV import
  (`core/docs/architecture/panels/csv-import.md`).

  Returns the user the `sub` belongs to as it is: an import never changes an existing user.
  A `sub` Next hasn't seen gets a user of its own, without a password, with a random
  placeholder address under the reserved `.invalid` domain until their first sign-in through
  the panel (`authenticate_member/2`), which gives it their address and dispatches
  `{:user, :created}`: before, there is no address to welcome them at. A `sub` that sign-in
  would always refuse is refused here too (`{:error, :invalid_sub}`, `valid_member_sub?/1`).
  """
  @spec enroll_member(method :: atom(), sub :: String.t()) ::
          {:ok, %{user: User.t(), created?: boolean()}}
          | {:error, :invalid_sub | Ecto.Changeset.t()}
  def enroll_member(method, sub) when is_atom(method) and is_binary(sub) do
    provider = Methods.provider_module(method)

    cond do
      not valid_member_sub?(sub) ->
        {:error, :invalid_sub}

      user = provider.get_user_by_sub(sub) ->
        {:ok, %{user: user, created?: false}}

      true ->
        register_enrolled_member(provider, method, sub)
    end
  end

  @enrolled_domain ".enrolled.invalid"

  @doc "Whether `email` is the placeholder an import gave a member who hasn't signed in yet."
  def enrolled_address?(email) when is_binary(email),
    do:
      Regex.match?(
        ~r/\A[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}@[a-z_]+\.enrolled\.invalid\z/,
        email
      )

  # Random, so no one can take a member's placeholder before the import gives it to them
  defp register_enrolled_member(provider, method, sub) do
    address = "#{Ecto.UUID.generate()}@#{method}#{@enrolled_domain}"

    Multi.new()
    |> Multi.insert(
      :user,
      User.sso_changeset(%User{}, %{email: address, creator: false, profile: %{}})
    )
    |> Multi.run(:satellite, fn _repo, %{user: user} ->
      provider.attach(user, %{"sub" => sub})
    end)
    |> Repo.commit()
    |> case do
      {:ok, %{user: user}} -> {:ok, %{user: user, created?: true}}
      {:error, _step, error, _changes} -> {:error, error}
    end
  end

  # The first sign-in of a member an import enrolled: the account gets the member's address
  defp claim_enrolled_member(provider, user, userinfo, address) do
    attrs = %{email: address, confirmed_at: provider.user_attrs(userinfo)[:confirmed_at]}

    with {:ok, user} <- put_member_address(provider, user, userinfo, attrs) do
      Signal.Public.dispatch!({:user, :created}, %{user: user})
      {:ok, %{user: user, first_time?: true}}
    end
  end

  # The panel changed the member's email: their account's address follows it
  defp move_member_address(provider, user, userinfo, address) do
    with {:ok, user} <- put_member_address(provider, user, userinfo, %{email: address}),
         do: {:ok, %{user: user, first_time?: false}}
  end

  # Gives the member's account the address in `attrs` and refreshes their satellite, in one
  # transaction; refused when another account holds the address (contract §2)
  defp put_member_address(
         provider,
         %User{id: user_id} = user,
         userinfo,
         %{email: address} = attrs
       ) do
    case Account.Public.get_user_by_email(address) do
      %User{id: other_id} when other_id != user_id ->
        {:error, :address_taken}

      _ ->
        Multi.new()
        |> Multi.update(
          :user,
          user
          |> Ecto.Changeset.cast(attrs, [:email, :confirmed_at])
          |> Ecto.Changeset.unique_constraint(:email)
        )
        |> Multi.run(:satellite, fn _repo, %{user: user} ->
          upsert_satellite(provider, user, userinfo)
        end)
        |> Repo.commit()
        |> case do
          {:ok, %{user: user}} -> {:ok, user}
          {:error, :user, %Ecto.Changeset{}, _changes} -> {:error, :address_taken}
          {:error, _step, error, _changes} -> {:error, error}
        end
    end
  end

  @member_sub ~r/\A[A-Za-z0-9._-]+\z/
  @max_local_part 64

  @doc """
  Whether a panel's sign-in can ever accept `sub` (contract §2): only letters, digits, `.`,
  `_` and `-`, and short enough for `<name>+<sub>` to fit in 64 characters with a
  one-character name.
  """
  def valid_member_sub?(sub) when is_binary(sub),
    do: Regex.match?(@member_sub, sub) and String.length(sub) <= @max_local_part - 2

  @doc """
  The `sub` exposed to researchers as the user's participant id, from the satellite of a
  sign-in method that exposes its `sub` (`Methods.expose_sub_methods/0`): the only place
  Next keeps it. `nil` for a user without one, such as one whose satellite was removed.
  """
  @spec member_sub(integer()) :: String.t() | nil
  def member_sub(user_id) when is_integer(user_id) do
    from(s in subquery(member_subs()), where: s.user_id == ^user_id, select: s.sub)
    |> Repo.one()
  end

  @doc """
  Every user's exposed `sub` (`member_sub/1`), one row `%{user_id, sub}` per user to join on:
  for a user with satellites of two such sign-ins, the one of the first in
  `Methods.expose_sub_methods/0`. Empty when the SaaS has no such sign-in.
  """
  @spec member_subs() :: Ecto.Query.t()
  def member_subs do
    queries =
      for {method, rank} <- Enum.with_index(Methods.expose_sub_methods()) do
        from(s in Methods.satellite(method),
          select: %{user_id: s.user_id, sub: s.sub, rank: type(^rank, :integer)}
        )
      end

    case queries do
      [] ->
        from(u in User, where: false, select: %{user_id: u.id, sub: type(^nil, :string)})

      [first | rest] ->
        union = Enum.reduce(rest, first, fn query, union -> union_all(union, ^query) end)

        from(s in subquery(union),
          distinct: s.user_id,
          order_by: [asc: s.user_id, asc: s.rank],
          select: %{user_id: s.user_id, sub: s.sub}
        )
    end
  end

  @doc false
  # `<name>+<sub>@<domain>` for a member whose panel gave `email`
  def member_address(email, sub) do
    with true <- valid_member_sub?(sub),
         [name, domain] when name != "" and domain != "" <- split_address(email),
         local_part = name <> "+" <> sub,
         true <- String.length(local_part) <= @max_local_part do
      {:ok, local_part <> "@" <> domain}
    else
      _ -> {:error, :invalid_sub}
    end
  end

  # At the last `@`: the domain never has one
  defp split_address(email) do
    case String.split(email, "@") do
      [_name, _domain] = parts ->
        parts

      [_ | _] = parts when length(parts) > 2 ->
        {domain, name} = List.pop_at(parts, -1)
        [Enum.join(name, "@"), domain]

      _ ->
        :error
    end
  end

  defp register_member(provider, userinfo, address) do
    if Account.Public.get_user_by_email(address) do
      {:error, :address_taken}
    else
      attrs = provider.user_attrs(userinfo) |> Map.put(:email, address)

      Multi.new()
      |> Multi.run(:user, fn _repo, _changes -> Account.Public.register_via_sso(attrs) end)
      |> Multi.run(:satellite, fn _repo, %{user: user} ->
        upsert_satellite(provider, user, userinfo)
      end)
      |> Repo.commit()
      |> case do
        {:ok, %{user: user}} -> {:ok, %{user: user, first_time?: true}}
        {:error, _step, error, _changes} -> {:error, error}
      end
    end
  end

  def authenticate_or_transfer(provider, userinfo, register_overrides \\ %{}) do
    email = provider.user_attrs(userinfo).email

    case Account.Public.get_user_by_email(email) do
      %User{} = user ->
        if is_nil(provider.get(user)) do
          {:transfer, user}
        else
          authenticate(provider, userinfo, register_overrides)
        end

      nil ->
        authenticate(provider, userinfo, register_overrides)
    end
  end

  def transfer(provider, satellite_key, %User{} = user, userinfo) do
    satellites =
      Methods.satellites()
      |> Map.values()

    selected_satellite = Methods.satellite(satellite_key)
    user_id = user.id

    Multi.new()
    |> Multi.run(:selected_identity, fn _repo, _changes ->
      upsert_satellite(provider, user, userinfo)
    end)
    |> Multi.run(:remove_other_identities, fn repo, _changes ->
      satellites
      |> Enum.reject(&(&1 == selected_satellite))
      |> Enum.each(fn satellite ->
        satellite
        |> Ecto.Queryable.to_query()
        |> where([s], s.user_id == ^user_id)
        |> repo.delete_all()
      end)

      {:ok, :removed}
    end)
    |> Repo.commit()
  end

  def remove_auth_methods(%User{} = user) do
    user_id = user.id

    Multi.new()
    |> Multi.run(:remove_identities, fn repo, _changes ->
      Methods.satellites()
      |> Map.values()
      |> Enum.each(fn satellite ->
        satellite
        |> Ecto.Queryable.to_query()
        |> where([s], s.user_id == ^user_id)
        |> repo.delete_all()
      end)

      {:ok, :removed}
    end)
    |> Repo.commit()
  end

  defp find_or_register(%{email: email} = attrs) do
    case Account.Public.get_user_by_email(email) do
      %User{} = existing ->
        {:ok, existing, false}

      nil ->
        with {:ok, user} <- Account.Public.register_via_sso(attrs) do
          {:ok, user, true}
        end
    end
  end

  # Dispatches `{:user, :provider_signed_in}` with the user and the provider module, so a
  # SaaS can act on a sign-in through a provider, such as giving the user a profile.
  defp upsert_satellite(provider, user, userinfo) do
    result =
      case provider.get(user) do
        nil -> provider.attach(user, userinfo)
        _existing -> {:ok, provider.refresh(user, userinfo)}
      end

    with {:ok, _satellite} <- result do
      Signal.Public.dispatch({:user, :provider_signed_in}, %{user: user, provider: provider})
    end

    result
  end
end
