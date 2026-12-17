defmodule Next.Frameworks.E2E.AccessFixtures do
  @moduledoc """
  The accounts and organisations of the E2E specs about who may do what:
  licenses, research institutes and a pool's researcher list.

  `setup!/1` puts each of them back in the state a spec starts from, so a spec
  that gave a license or added a member on an earlier run starts fresh. Only
  these E2E accounts and organisations change; the Panl pool only loses or
  gains these E2E accounts on its researcher list.

  The admin is an admin through the environment's admin list (`APP_ADMINS`,
  `*@eyra.co` on dev); the other accounts are on example.org, so they are not.
  """

  require Logger

  alias Systems.Account
  alias Systems.Admin
  alias Systems.License
  alias Systems.Org
  alias Systems.Pool

  @admin_email "e2e-admin@eyra.co"
  @license_researcher_email "e2e-license-researcher@example.org"
  @pool_researcher_email "e2e-pool-researcher@example.org"
  @institute_member_email "e2e-institute-member@example.org"

  @research_institute ["e2e_research_institute"]
  @institute_candidate ["e2e_institute_candidate"]

  @doc """
  Resets the fixtures and returns what the specs need of them. Without the
  admin on the admin list it changes nothing and returns no fixtures: the
  specs that need them skip, and the other E2E specs still run.
  """
  def setup!(password) do
    admin = get_or_create_creator!(@admin_email, password)

    if Admin.Public.admin?(admin) do
      reset!(admin, password)
    else
      Logger.warning("[E2E] #{@admin_email} is no admin here (APP_ADMINS): no access fixtures")
      %{}
    end
  end

  defp reset!(admin, password) do
    license_researcher = get_or_create_creator!(@license_researcher_email, password)
    pool_researcher = get_or_create_creator!(@pool_researcher_email, password)
    institute_member = get_or_create_creator!(@institute_member_email, password)
    panl = Pool.Assembly.get_or_create_panl()

    # Licenses and pay-in: no license and no institute, but on the Panl
    # researcher list, so the Panl study and its Add participants are there.
    all_off = Map.new(License.Public.licenses(), &{&1, :off})
    :ok = License.Public.save(admin, license_researcher, all_off)
    :ok = Pool.Public.add_researcher(panl, license_researcher, admin)

    research_institute = get_or_create_org!(@research_institute, "E2E Research Institute")

    {:ok, research_institute} =
      Org.Public.mark_research_institute(research_institute, true, admin)

    remove_member(research_institute, license_researcher, admin)

    # Pool researchers: not on the Panl researcher list yet.
    :ok = Pool.Public.remove_researcher(panl, pool_researcher, admin)

    # Institute and members: an organisation that isn't a research institute
    # and has no members.
    candidate = get_or_create_org!(@institute_candidate, "E2E Institute Candidate")
    {:ok, candidate} = Org.Public.mark_research_institute(candidate, false, admin)

    for %{user: member} <- Org.Public.list_memberships(candidate),
        do: Org.Public.remove_member(candidate, member, admin)

    %{
      admin_email: admin.email,
      license_researcher_email: license_researcher.email,
      pool_researcher_email: pool_researcher.email,
      institute_member_email: institute_member.email,
      panl_pool_id: panl.id,
      research_institute_id: research_institute.id,
      institute_candidate_id: candidate.id
    }
  end

  defp get_or_create_creator!(email, password) do
    case Account.Public.get_user_by_email(email) do
      nil ->
        Mica.Factories.insert!(:member, %{
          email: email,
          password: password,
          creator: true,
          confirmed_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
        })

      user ->
        user
    end
  end

  defp get_or_create_org!(identifier, name) do
    Org.Public.get_node(identifier) ||
      Org.Public.create_node!(identifier, [{:en, name}], [{:en, name}])
  end

  defp remove_member(org, user, admin) do
    if Org.Public.member?(org, user), do: Org.Public.remove_member(org, user, admin)
  end
end
