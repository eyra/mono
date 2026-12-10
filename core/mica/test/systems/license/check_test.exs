defmodule Systems.License.CheckTest do
  use Mica.DataCase, async: false

  alias Systems.License
  alias Systems.Org
  alias Systems.Pool

  @now ~U[2026-11-26 12:00:00Z]
  @target %{pool: nil}

  setup do
    admin = Factories.insert!(:admin, %{email: "admin1@example.org"})
    researcher = Factories.insert!(:creator)
    institute = research_institute(admin, "check_institute")

    %{admin: admin, researcher: researcher, institute: institute}
  end

  describe "check/4 for :pay_in" do
    test "passes a member of a research institute with the Pay-in license, on what it rests on",
         %{admin: admin, researcher: researcher, institute: institute} do
      :ok = Org.Public.add_member(institute, researcher, admin)
      {:ok, license} = License.Public.grant(researcher, :pay_in, ~D[2026-12-31], admin)

      assert {:ok, %{license: %License.Model{id: license_id}, membership: membership}} =
               License.Public.check(researcher, :pay_in, @target, @now)

      assert license_id == license.id
      assert %Org.MembershipModel{org_id: org_id, user_id: user_id} = membership
      assert {org_id, user_id} == {institute.id, researcher.id}
    end

    test "refuses a researcher in no research institute",
         %{admin: admin, researcher: researcher} do
      {:ok, _} = License.Public.grant(researcher, :pay_in, ~D[2026-12-31], admin)

      assert {:error, [:no_research_institute]} =
               License.Public.check(researcher, :pay_in, @target, @now)
    end

    test "refuses a member of an organisation that isn't a research institute",
         %{admin: admin, researcher: researcher} do
      org = Factories.insert!(:org_node, %{identifier: ["check_plain_org"]})
      :ok = Org.Public.add_member(org, researcher, admin)
      {:ok, _} = License.Public.grant(researcher, :pay_in, ~D[2026-12-31], admin)

      assert {:error, [:no_research_institute]} =
               License.Public.check(researcher, :pay_in, @target, @now)
    end

    test "refuses a researcher without the Pay-in license, also with Publish",
         %{admin: admin, researcher: researcher, institute: institute} do
      :ok = Org.Public.add_member(institute, researcher, admin)
      {:ok, _} = License.Public.grant(researcher, :publish, ~D[2026-12-31], admin)

      assert {:error, [{:no_license, :pay_in}]} =
               License.Public.check(researcher, :pay_in, @target, @now)
    end

    test "refuses once the Pay-in license is switched off",
         %{admin: admin, researcher: researcher, institute: institute} do
      :ok = Org.Public.add_member(institute, researcher, admin)
      {:ok, license} = License.Public.grant(researcher, :pay_in, ~D[2026-12-31], admin)
      {:ok, _} = license |> License.Model.revoke_changeset(admin) |> Repo.update()

      assert {:error, [{:no_license, :pay_in}]} =
               License.Public.check(researcher, :pay_in, @target, @now)
    end

    test "refuses once the Pay-in license is past its end date in Amsterdam",
         %{admin: admin, researcher: researcher, institute: institute} do
      :ok = Org.Public.add_member(institute, researcher, admin)
      {:ok, _} = License.Public.grant(researcher, :pay_in, ~D[2026-11-26], admin)

      assert {:ok, _} = License.Public.check(researcher, :pay_in, @target, @now)

      assert {:error, [{:license_ended, :pay_in}]} =
               License.Public.check(researcher, :pay_in, @target, ~U[2026-11-26 23:00:00Z])
    end

    test "returns every failing reason at once", %{researcher: researcher} do
      assert {:error, [:no_research_institute, {:no_license, :pay_in}]} =
               License.Public.check(researcher, :pay_in, @target, @now)
    end

    test "refuses the next pay-in at once when the member is removed",
         %{admin: admin, researcher: researcher, institute: institute} do
      :ok = Org.Public.add_member(institute, researcher, admin)
      {:ok, _} = License.Public.grant(researcher, :pay_in, ~D[2026-12-31], admin)
      assert {:ok, _} = License.Public.check(researcher, :pay_in, @target, @now)

      Org.Public.remove_member(institute, researcher, admin)

      assert {:error, [:no_research_institute]} =
               License.Public.check(researcher, :pay_in, @target, @now)
    end

    test "rests on the oldest current membership of a researcher in several research institutes",
         %{admin: admin, researcher: researcher, institute: institute} do
      other = research_institute(admin, "check_other_institute")
      :ok = Org.Public.add_member(other, researcher, admin)
      :ok = Org.Public.add_member(institute, researcher, admin)
      backdate_membership(other, researcher, -60)
      {:ok, _} = License.Public.grant(researcher, :pay_in, ~D[2026-12-31], admin)

      assert {:ok, %{membership: %{org_id: org_id}}} =
               License.Public.check(researcher, :pay_in, @target, @now)

      assert org_id == other.id
    end
  end

  describe "check/4 for :pay_in on a study whose template targets a pool" do
    setup %{admin: admin, researcher: researcher, institute: institute} do
      :ok = Org.Public.add_member(institute, researcher, admin)
      {:ok, _} = License.Public.grant(researcher, :pay_in, ~D[2026-12-31], admin)
      %{pool: Factories.insert!(:pool, %{name: "check_pool", director: :citizen})}
    end

    test "passes a researcher on the pool's researcher list",
         %{admin: admin, researcher: researcher, pool: pool} do
      :ok = Pool.Public.add_researcher(pool, researcher, admin)

      assert {:ok, %{license: %License.Model{}, membership: %Org.MembershipModel{}}} =
               License.Public.check(researcher, :pay_in, %{pool: pool}, @now)
    end

    test "refuses a researcher not on the pool's researcher list",
         %{researcher: researcher, pool: %{id: pool_id} = pool} do
      assert {:error, [{:not_on_researcher_list, %Pool.Model{id: ^pool_id}}]} =
               License.Public.check(researcher, :pay_in, %{pool: pool}, @now)
    end

    test "refuses a researcher only on another pool's list of the same organisation",
         %{admin: admin, researcher: researcher, pool: pool} do
      other =
        Factories.insert!(:pool, %{
          name: "check_other_pool",
          director: :citizen,
          org_node: pool.org
        })

      :ok = Pool.Public.add_researcher(other, researcher, admin)

      assert {:error, [{:not_on_researcher_list, _}]} =
               License.Public.check(researcher, :pay_in, %{pool: pool}, @now)
    end

    test "refuses the next pay-in at once when the researcher is removed from the list",
         %{admin: admin, researcher: researcher, pool: pool} do
      :ok = Pool.Public.add_researcher(pool, researcher, admin)
      assert {:ok, _} = License.Public.check(researcher, :pay_in, %{pool: pool}, @now)

      :ok = Pool.Public.remove_researcher(pool, researcher, admin)

      assert {:error, [{:not_on_researcher_list, _}]} =
               License.Public.check(researcher, :pay_in, %{pool: pool}, @now)
    end

    test "returns the list next to every other failing reason", %{pool: pool} do
      newcomer = Factories.insert!(:creator)

      assert {:error,
              [:no_research_institute, {:no_license, :pay_in}, {:not_on_researcher_list, _}]} =
               License.Public.check(newcomer, :pay_in, %{pool: pool}, @now)
    end

    test "refuses in a pool without an organisation, pointing to support", %{
      researcher: researcher
    } do
      pool = Factories.insert!(:pool, %{name: "orphan_pool", director: :citizen, org_node: nil})

      assert {:error, [{:no_pool_manager, _}]} =
               License.Public.check(researcher, :pay_in, %{pool: pool}, @now)
    end
  end

  describe "check/4 for :advert_online" do
    setup do
      %{pool: Factories.insert!(:pool, %{name: "check_pool", director: :citizen})}
    end

    test "passes a researcher with the Publish license on the pool's list, without an institute or Pay-in",
         %{admin: admin, researcher: researcher, pool: pool} do
      {:ok, license} = License.Public.grant(researcher, :publish, ~D[2026-12-31], admin)
      :ok = Pool.Public.add_researcher(pool, researcher, admin)

      assert {:ok, %{license: %License.Model{id: license_id}}} =
               License.Public.check(researcher, :advert_online, %{pool: pool}, @now)

      assert license_id == license.id
    end

    test "refuses a researcher with the Publish license who isn't on the pool's list",
         %{admin: admin, researcher: researcher, pool: pool} do
      {:ok, _} = License.Public.grant(researcher, :publish, ~D[2026-12-31], admin)

      assert {:error, [{:not_on_researcher_list, _}]} =
               License.Public.check(researcher, :advert_online, %{pool: pool}, @now)
    end

    test "refuses a researcher on the pool's list without the Publish license",
         %{admin: admin, researcher: researcher, pool: pool} do
      :ok = Pool.Public.add_researcher(pool, researcher, admin)

      assert {:error, [{:no_license, :publish}]} =
               License.Public.check(researcher, :advert_online, %{pool: pool}, @now)
    end

    test "returns both reasons at once", %{researcher: researcher, pool: pool} do
      assert {:error, [{:no_license, :publish}, {:not_on_researcher_list, _}]} =
               License.Public.check(researcher, :advert_online, %{pool: pool}, @now)
    end

    test "refuses in a pool without an organisation, pointing to support: it has no pool manager",
         %{admin: admin, researcher: researcher} do
      {:ok, _} = License.Public.grant(researcher, :publish, ~D[2026-12-31], admin)
      pool = Factories.insert!(:pool, %{name: "orphan_pool", director: :citizen, org_node: nil})

      assert {:error, :forbidden} = Pool.Public.add_researcher(pool, researcher, admin)

      assert {:error, [{:no_pool_manager, _}]} =
               License.Public.check(researcher, :advert_online, %{pool: pool}, @now)
    end
  end

  describe "check/4 for :publish" do
    test "passes a researcher with the Publish license, on that license",
         %{admin: admin, researcher: researcher} do
      {:ok, license} = License.Public.grant(researcher, :publish, ~D[2026-12-31], admin)

      assert {:ok, %{license: %License.Model{id: license_id}}} =
               License.Public.check(researcher, :publish, %{}, @now)

      assert license_id == license.id
    end

    test "needs no research institute and no place on a pool's list",
         %{admin: admin, researcher: researcher} do
      {:ok, _} = License.Public.grant(researcher, :publish, ~D[2026-12-31], admin)

      assert {:ok, _} = License.Public.check(researcher, :publish, @target, @now)
    end

    test "refuses a researcher without the Publish license", %{researcher: researcher} do
      assert {:error, [{:no_license, :publish}]} =
               License.Public.check(researcher, :publish, %{}, @now)
    end

    test "refuses a researcher with Pay-in alone",
         %{admin: admin, researcher: researcher, institute: institute} do
      :ok = Org.Public.add_member(institute, researcher, admin)
      {:ok, _} = License.Public.grant(researcher, :pay_in, ~D[2026-12-31], admin)

      assert {:error, [{:no_license, :publish}]} =
               License.Public.check(researcher, :publish, %{}, @now)
    end

    test "refuses once the Publish license is switched off",
         %{admin: admin, researcher: researcher} do
      {:ok, license} = License.Public.grant(researcher, :publish, ~D[2026-12-31], admin)
      {:ok, _} = license |> License.Model.revoke_changeset(admin) |> Repo.update()

      assert {:error, [{:no_license, :publish}]} =
               License.Public.check(researcher, :publish, %{}, @now)
    end

    test "refuses once the Publish license is past its end date in Amsterdam",
         %{admin: admin, researcher: researcher} do
      {:ok, _} = License.Public.grant(researcher, :publish, ~D[2026-11-26], admin)

      assert {:ok, _} = License.Public.check(researcher, :publish, %{}, @now)

      assert {:error, [{:license_ended, :publish}]} =
               License.Public.check(researcher, :publish, %{}, ~U[2026-11-26 23:00:00Z])
    end
  end

  describe "check/4 guards" do
    @tag action: :unknown
    test "crashes on an action it doesn't know", %{researcher: researcher, action: action} do
      assert_raise FunctionClauseError, fn ->
        License.Public.check(researcher, action, @target, @now)
      end
    end

    @tag target: %{}
    test "crashes on a pay-in target without its pool", %{researcher: researcher, target: target} do
      assert_raise FunctionClauseError, fn ->
        License.Public.check(researcher, :pay_in, target, @now)
      end
    end
  end

  describe "Reason" do
    @reasons [
      :no_research_institute,
      {:no_license, :publish},
      {:no_license, :pay_in},
      {:license_ended, :publish},
      {:license_ended, :pay_in}
    ]

    test "says each reason in its own words, never as a raw key" do
      texts = Enum.map(@reasons, &License.Reason.text/1)

      assert Enum.uniq(texts) == texts
      refute Enum.any?(texts, &String.starts_with?(&1, "reason."))
    end

    test "tells what to ask the helpdesk for, never as a raw key" do
      helps = [License.Reason.help_several() | Enum.map(@reasons, &License.Reason.help/1)]

      refute Enum.any?(helps, &String.starts_with?(&1, "help."))
    end

    test "tells a researcher not on a pool's list that the pool's manager can add them" do
      reason = {:not_on_researcher_list, %Pool.Model{name: "Campus"}}

      assert License.Reason.text(reason) == "You're not on Campus's researcher list."
      assert License.Reason.help(reason) == "Ask the pool's manager to add you."
    end

    test "tells a researcher in a pool without a pool manager to ask the helpdesk" do
      reason = {:no_pool_manager, %Pool.Model{name: "Campus"}}

      assert License.Reason.text(reason) ==
               "Campus has no pool manager who can add you to its researcher list."

      assert License.Reason.help(reason) == "Ask for help through the helpdesk."
    end
  end

  defp research_institute(admin, identifier) do
    org = Factories.insert!(:org_node, %{identifier: [identifier]})
    {:ok, org} = Org.Public.mark_research_institute(org, true, admin)
    org
  end

  defp backdate_membership(%{id: org_id}, %{id: user_id}, minutes) do
    inserted_at =
      NaiveDateTime.utc_now()
      |> NaiveDateTime.add(minutes * 60)
      |> NaiveDateTime.truncate(:second)

    from(m in Org.MembershipModel, where: m.org_id == ^org_id and m.user_id == ^user_id)
    |> Repo.update_all(set: [inserted_at: inserted_at])
  end
end
