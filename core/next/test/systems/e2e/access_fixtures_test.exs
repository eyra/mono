defmodule Next.Systems.E2E.AccessFixturesTest do
  # Swaps the global admin list and the global Panl pool.
  use Mica.DataCase, async: false
  use Mica.FeatureFlags.Test

  alias Next.Frameworks.E2E.AccessFixtures
  alias Next.Systems.Announcement
  alias Systems.Account
  alias Systems.License
  alias Systems.NextAction
  alias Systems.Org
  alias Systems.Pool
  alias Systems.Project

  @password "E2ETestPassword123!"

  setup do
    admins = Mica.Env.get(:admins)
    on_exit(fn -> Application.put_env(:mica, :admins, admins) end)
    Application.put_env(:mica, :admins, Systems.Admin.Public.compile(["*@eyra.co"]))

    set_feature_flag(:panl_post_launch, true)
    :ok
  end

  defp user(email), do: Account.Public.get_user_by_email(email)

  # An announcement to `admin` alone, published and delivered: unread, with its To-do.
  defp delivered_announcement(admin) do
    {:ok, draft} =
      Announcement.Public.create_announcement(admin, %{
        title: "E2E",
        summary: "E2E",
        body: "<div>E2E</div>",
        audience: :people,
        audience_user_ids: [admin.id]
      })

    {:ok, published} = Announcement.Public.publish_announcement(draft)
    {:ok, 1} = Announcement.Public.deliver_announcement(published.id)
    published
  end

  # The E2E specs run against one long-lived environment: what a spec changed
  # on an earlier run must not be there when the next run starts.
  test "a second setup puts back what the specs changed" do
    first = AccessFixtures.setup(@password)
    admin = user(first.admin_email)
    researcher = user(first.license_researcher_email)
    institute = Org.Public.get_node!(first.research_institute_id)
    panl = Pool.Assembly.get_or_create_panl()

    # What the licenses and pay-in specs do.
    end_date = License.Public.end_date(:days_90)

    :ok =
      License.Public.save(admin, researcher, %{publish: {:on, end_date}, pay_in: {:on, end_date}})

    :ok = Org.Public.add_member(institute, researcher, admin)
    {:ok, _} = Project.Assembly.create("A study of an earlier run", researcher, :empty)

    assert AccessFixtures.setup(@password) == first

    refute License.Public.active?(researcher, :publish)
    refute License.Public.active?(researcher, :pay_in)
    refute Org.Public.member?(institute, researcher)
    assert Pool.Public.researcher?(panl, researcher)
    assert [] = Project.Public.list_owned_projects(researcher)
    assert Org.NodeModel.research_institute?(Org.Public.get_node!(institute.id))
  end

  test "a second setup takes the pool researcher off the Panl list, empties the candidate and removes announcements" do
    first = AccessFixtures.setup(@password)
    admin = user(first.admin_email)
    pool_researcher = user(first.pool_researcher_email)
    member = user(first.institute_member_email)
    panl = Pool.Public.get!(first.panl_pool_id)
    candidate = Org.Public.get_node!(first.institute_candidate_id)

    # What the pool researchers, research institute and announcements specs do.
    :ok = Pool.Public.add_researcher(panl, pool_researcher, admin)
    {:ok, _} = Project.Assembly.create("A study of an earlier run", pool_researcher, :empty)
    {:ok, candidate} = Org.Public.mark_research_institute(candidate, true, admin)
    :ok = Org.Public.add_member(candidate, member, admin)
    announcement = delivered_announcement(admin)
    assert %{} = NextAction.Public.next_best_action(admin)

    assert AccessFixtures.setup(@password) == first

    # Gone, also its unread To-do: the admin's Desktop still opens.
    refute Announcement.Public.get_announcement(announcement.id)
    assert NextAction.Public.count_next_actions(admin) == 0
    refute Pool.Public.researcher?(panl, pool_researcher)
    assert [] = Project.Public.list_owned_projects(pool_researcher)
    candidate = Org.Public.get_node!(candidate.id)
    refute Org.NodeModel.research_institute?(candidate)
    assert [] = Org.Public.list_memberships(candidate)
  end

  # The other E2E specs, such as donate, still get their fixtures.
  test "without the admin on the admin list, provides nothing and makes no accounts" do
    Application.put_env(:mica, :admins, Systems.Admin.Public.compile(["admin1@example.org"]))

    assert AccessFixtures.setup(@password) == %{}
    refute user("e2e-admin@eyra.co")
    refute user("e2e-license-researcher@example.org")
  end

  test "a reset that fails provides nothing instead of failing the whole E2E setup" do
    # A Panl pool without an organisation: nobody may change its researcher list.
    Mica.Factories.insert!(:pool, %{name: "Panl", director: :citizen, org: nil})

    assert AccessFixtures.setup(@password) == %{}
  end
end
