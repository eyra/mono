# `Next.Systems.Profile.Public`
[🔗](https://github.com/eyra/mono/blob/main/next/systems/profile/_public.ex#L1)

The profiles a user can have (`kinds/0`), which build the app's Home, and how a user
gets one besides a sign-in through Centerdata (`Next.Systems.Liss`): an account whose
email address is in a domain of `@domains` gets that domain's profile when it is
created (`Profile.Switch`) or signs up with a code (`Account.OtpSignin`), and the seeds
give it to the accounts that already exist. A system admin adds and removes profiles
in a user's dialog on Admin → Users.

Not every way to an account proves its address (the seeds take every stored one), so
a domain profile must never gate access: `eyra` only shows the user their own studies.

# `domain_profile`

The profile an email address gets by its domain, or nil.

# `give_domain_profile`

Gives the user the profile of their email address's domain, if it has one.

# `give_domain_profiles`

Gives each domain's profile to the accounts in that domain that don't have it yet.

# `kinds`

The SaaS's profiles (`Mica.SaaS.profiles/0`) that are a `Profile.Kind`, in that order.

# `kinds_of`

The kinds of the user's profiles, in `kinds/0` order; a name no kind has is left out.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
