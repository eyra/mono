defmodule Next.Systems.Profile.Public do
  @moduledoc """
  The profiles a user can have (`kinds/0`), which build the app's Home, and how a user
  gets one besides a sign-in through Centerdata (`Next.Systems.Liss`): an account whose
  email address is in a domain of `@domains` gets that domain's profile when it is
  created (`Profile.Switch`) or signs up with a code (`Account.OtpSignin`), and the seeds
  give it to the accounts that already exist. A system admin adds and removes profiles
  in a user's dialog on Admin → Users.

  Not every way to an account proves its address (the seeds take every stored one), so
  a domain profile must never gate access: `eyra` only shows the user their own studies.
  """
  import Ecto.Query

  alias Mica.Repo
  alias Next.Systems.Profile
  alias Systems.Account

  # Eyra's own domain, so in code rather than in config: a bundle's config may only set the
  # SaaS, its account methods and its pool assets (Next.Config.BundleConfigTest).
  @domains %{"eyra.co" => "eyra"}

  @doc "The SaaS's profiles (`Mica.SaaS.profiles/0`) that are a `Profile.Kind`, in that order."
  def kinds, do: Enum.filter(Mica.SaaS.profiles(), &kind?/1)

  defp kind?(profile),
    do:
      Profile.Kind in List.flatten(
        Keyword.get_values(profile.module_info(:attributes), :behaviour)
      )

  @doc "The kinds of the user's profiles, in `kinds/0` order; a name no kind has is left out."
  def kinds_of(%Account.User{profiles: names}),
    do: Enum.filter(kinds(), fn kind -> kind.name() in names end)

  @doc "The profile an email address gets by its domain, or nil."
  def domain_profile(email) when is_binary(email) do
    case String.split(email, "@") do
      [_local, domain] -> Map.get(@domains, String.downcase(domain))
      _ -> nil
    end
  end

  @doc "Gives the user the profile of their email address's domain, if it has one."
  def give_domain_profile(%Account.User{email: email} = user) do
    case domain_profile(email) do
      nil -> :ok
      name -> Account.Public.add_profile(user, name)
    end
  end

  @doc "Gives each domain's profile to the accounts in that domain that don't have it yet."
  def give_domain_profiles do
    for {domain, name} <- @domains do
      from(u in Account.User,
        where: ilike(u.email, ^"%@#{domain}") and fragment("NOT (? = ANY(?))", ^name, u.profiles)
      )
      |> Repo.update_all(push: [profiles: name])
    end

    :ok
  end
end
