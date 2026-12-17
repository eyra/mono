defmodule Next.Systems.E2E.AccessFixturesTest do
  # Swaps the global admin list and the global Panl pool.
  use Mica.DataCase, async: false
  use Mica.FeatureFlags.Test

  alias Next.Frameworks.E2E.AccessFixtures
  alias Systems.Account
  alias Systems.License
  alias Systems.Org
  alias Systems.Pool

  @password "E2ETestPassword123!"

  setup do
    admins = Mica.Env.get(:admins)
    on_exit(fn -> Application.put_env(:mica, :admins, admins) end)
    Application.put_env(:mica, :admins, Systems.Admin.Public.compile(["*@eyra.co"]))

    set_feature_flag(:panl_post_launch, true)
    :ok
  end

  defp user(email), do: Account.Public.get_user_by_email(email)

  # The E2E specs run against one long-lived environment: what a spec changed
  # on an earlier run must not be there when the next run starts.
  test "a second setup puts back what the specs changed" do
    first = AccessFixtures.setup!(@password)
    admin = user(first.admin_email)
    license_researcher = user(first.license_researcher_email)
    pool_researcher = user(first.pool_researcher_email)
    member = user(first.institute_member_email)
    panl = Pool.Public.get!(first.panl_pool_id)
    institute = Org.Public.get_node!(first.research_institute_id)
    candidate = Org.Public.get_node!(first.institute_candidate_id)

    # What the licenses, pay-in, pool and institute specs do.
    end_date = License.Public.end_date(:days_90)

    :ok =
      License.Public.save(admin, license_researcher, %{
        publish: {:on, end_date},
        pay_in: {:on, end_date}
      })

    :ok = Org.Public.add_member(institute, license_researcher, admin)
    :ok = Pool.Public.add_researcher(panl, pool_researcher, admin)
    {:ok, candidate} = Org.Public.mark_research_institute(candidate, true, admin)
    :ok = Org.Public.add_member(candidate, member, admin)

    second = AccessFixtures.setup!(@password)

    assert second == first
    refute License.Public.active?(license_researcher, :publish)
    refute License.Public.active?(license_researcher, :pay_in)
    refute Org.Public.member?(institute, license_researcher)
    assert Pool.Public.researcher?(panl, license_researcher)
    refute Pool.Public.researcher?(panl, pool_researcher)

    candidate = Org.Public.get_node!(candidate.id)
    refute Org.NodeModel.research_institute?(candidate)
    assert [] = Org.Public.list_memberships(candidate)
    assert Org.NodeModel.research_institute?(Org.Public.get_node!(institute.id))
  end

  # The other E2E specs, such as donate, still get their fixtures.
  test "without the admin on the admin list, provides nothing and changes nothing" do
    Application.put_env(:mica, :admins, Systems.Admin.Public.compile(["admin1@example.org"]))

    assert AccessFixtures.setup!(@password) == %{}
    refute Account.Public.get_user_by_email("e2e-license-researcher@example.org")
  end
end
