defmodule Next.Systems.Content.PublishCheckTest do
  @moduledoc """
  Publishing a study, an advert or a leaderboard goes through
  `License.Public.check/4` (UC-LINK-03): with the Publish license on it goes
  online; an advert also needs its researcher on its pool's researcher list
  (`:advert_online`). Otherwise nothing goes online and the dialog says why
  and who to ask.
  """

  use NextWeb.ConnCase, async: false
  import Phoenix.LiveViewTest
  import Phoenix.Component, only: [assign: 2]
  import Mock

  alias Mica.Factories
  alias Mica.Repo
  alias Next.Systems.Graphite
  alias Systems.Advert
  alias Systems.Assignment
  alias Systems.License
  alias Systems.Pool
  alias Systems.Project

  @dialog "[data-testid='publish-blocked']"
  @reason "[data-testid='publish-blocked-reason']"
  @helpdesk_button "[data-testid='publish-helpdesk-button']"

  setup :login_as_creator

  setup %{user: researcher} do
    branch =
      Promox.new()
      |> Promox.stub(Frameworks.Concept.Branch, :hierarchy, fn _ -> [] end)

    admin = Factories.insert!(:admin, %{email: "admin1@example.org"})
    %{admin: admin, branch: branch, researcher: researcher}
  end

  describe "the study" do
    setup :create_study

    test "stays offline and shows why without the Publish license",
         %{conn: conn, study: study} do
      view = open(conn, ~m"/assignment/#{study.id}/content")

      publish(view)

      assert %{status: :concept} = Repo.reload!(study)
      assert reasons(view) == [License.Reason.text({:no_license, :publish})]
      assert has_element?(view, @helpdesk_button)
    end

    test "stays offline and shows why once the Publish license has ended",
         %{conn: conn, researcher: researcher, admin: admin, study: study} do
      {:ok, _} =
        License.Public.grant(researcher, :publish, Date.add(Date.utc_today(), -1), admin)

      view = open(conn, ~m"/assignment/#{study.id}/content")

      publish(view)

      assert %{status: :concept} = Repo.reload!(study)
      assert reasons(view) == [License.Reason.text({:license_ended, :publish})]
    end

    test "a crafted publish event puts nothing online once the license is switched off",
         %{conn: conn, researcher: researcher, admin: admin, study: study} do
      license = give_publish(researcher, admin)
      view = open(conn, ~m"/assignment/#{study.id}/content")

      {:ok, _} = license |> License.Model.revoke_changeset(admin) |> Repo.update()
      publish(view)

      assert %{status: :concept} = Repo.reload!(study)
      assert reasons(view) == [License.Reason.text({:no_license, :publish})]
    end

    test "refuses a co-owner without the Publish license while the creator passes",
         %{conn: conn, researcher: researcher, admin: admin, project: project, study: study} do
      give_publish(researcher, admin)
      co_owner = Factories.insert!(:creator)
      Project.Public.add_owner!(project, co_owner)
      {:ok, conn: conn, user: _} = login(co_owner, %{conn: conn})

      view = open(conn, ~m"/assignment/#{study.id}/content")
      publish(view)

      assert %{status: :concept} = Repo.reload!(study)
      assert reasons(view) == [License.Reason.text({:no_license, :publish})]
    end
  end

  describe "the advert" do
    setup %{researcher: researcher} do
      advert = Advert.Factories.create_advert(researcher, :accepted, 1)
      %{advert: advert, pool: Pool.Public.get_by_submission!(advert.submission, [:org])}
    end

    test "stays offline and shows both reasons without the Publish license or a place on the list",
         %{conn: conn, advert: advert, pool: pool, branch: branch} do
      %{status: status} = advert
      view = open(conn, ~m"/advert/#{advert.id}/content", branch)

      publish(view)

      assert %{status: ^status} = Repo.reload!(advert)

      assert reasons(view) == [
               License.Reason.text({:no_license, :publish}),
               License.Reason.text({:not_on_researcher_list, pool})
             ]
    end

    test "stays offline with the Publish license when the researcher isn't on the pool's list",
         %{conn: conn, researcher: researcher, admin: admin, advert: advert, pool: pool} = context do
      give_publish(researcher, admin)
      %{status: status} = advert
      view = open(conn, ~m"/advert/#{advert.id}/content", context.branch)

      publish(view)

      assert %{status: ^status} = Repo.reload!(advert)
      assert reasons(view) == [License.Reason.text({:not_on_researcher_list, pool})]
    end

    test "a crafted publish event puts nothing online once the researcher is removed from the list",
         %{conn: conn, researcher: researcher, admin: admin, advert: advert, pool: pool} = context do
      give_publish(researcher, admin)
      :ok = Pool.Public.add_researcher(pool, researcher, admin)
      %{status: status} = advert
      view = open(conn, ~m"/advert/#{advert.id}/content", context.branch)

      :ok = Pool.Public.remove_researcher(pool, researcher, admin)
      publish(view)

      assert %{status: ^status} = Repo.reload!(advert)
      assert reasons(view) == [License.Reason.text({:not_on_researcher_list, pool})]
    end
  end

  describe "the leaderboard" do
    setup %{researcher: researcher} do
      auth_node = Factories.insert!(:auth_node)

      Factories.insert!(:role_assignment, %{
        node: auth_node,
        role: :owner,
        principal_id: researcher.id
      })

      leaderboard = Graphite.Factories.create_leaderboard(%{auth_node: auth_node})
      %{leaderboard: leaderboard |> Ecto.Changeset.change(status: :concept) |> Repo.update!()}
    end

    test "stays offline and shows why without the Publish license",
         %{conn: conn, leaderboard: leaderboard, branch: branch} do
      view = open(conn, ~m"/graphite/leaderboard/#{leaderboard.id}/content", branch)

      publish(view)

      assert %{status: :concept} = Repo.reload!(leaderboard)
      assert reasons(view) == [License.Reason.text({:no_license, :publish})]
    end
  end

  # UC-LINK-03 A2: support or the pool manager changes a condition while the
  # dialog is open; the page runs the check again without a reload.
  describe "a condition that changes while the dialog is open" do
    setup :create_study

    test "the study's dialog closes once support gives the Publish license",
         %{conn: conn, researcher: researcher, admin: admin, study: study} do
      view = open(conn, ~m"/assignment/#{study.id}/content")
      publish(view)
      assert has_element?(view, @dialog)

      :ok = License.Public.save(admin, researcher, %{publish: {:on, in_30_days()}})

      refute has_element?(view, @dialog)
      publish(view)
      assert %{status: :online} = Repo.reload!(study)
    end

    test "the leaderboard's dialog closes once support gives the Publish license",
         %{conn: conn, researcher: researcher, admin: admin, project: project} = context do
      auth_node = Factories.insert!(:auth_node)

      Factories.insert!(:role_assignment, %{
        node: auth_node,
        role: :owner,
        principal_id: researcher.id
      })

      leaderboard =
        Graphite.Factories.create_leaderboard(%{auth_node: auth_node})
        |> Ecto.Changeset.change(status: :concept)
        |> Repo.update!()

      put_in_project(project, leaderboard_id: leaderboard.id)
      view = open(conn, ~m"/graphite/leaderboard/#{leaderboard.id}/content", context.branch)
      publish(view)
      assert has_element?(view, @dialog)

      :ok = License.Public.save(admin, researcher, %{publish: {:on, in_30_days()}})

      refute has_element?(view, @dialog)
    end

    test "the advert's dialog adds the license once support switches it off",
         %{conn: conn, researcher: researcher, admin: admin, project: project} = context do
      %{advert: advert, pool: pool} = create_advert(researcher, project)
      give_publish(researcher, admin)
      view = open(conn, ~m"/advert/#{advert.id}/content", context.branch)
      publish(view)
      assert reasons(view) == [License.Reason.text({:not_on_researcher_list, pool})]

      :ok = License.Public.save(admin, researcher, %{publish: :off})

      assert reasons(view) == [
               License.Reason.text({:no_license, :publish}),
               License.Reason.text({:not_on_researcher_list, pool})
             ]
    end

    test "the advert's dialog closes once the pool manager puts the researcher on the list",
         %{conn: conn, researcher: researcher, admin: admin, project: project} = context do
      %{advert: advert, pool: pool} = create_advert(researcher, project)
      give_publish(researcher, admin)
      view = open(conn, ~m"/advert/#{advert.id}/content", context.branch)
      publish(view)
      assert has_element?(view, @dialog)

      :ok = Pool.Public.add_researcher(pool, researcher, admin)

      refute has_element?(view, @dialog)
    end

    test "the advert's dialog adds the list once the pool manager takes the researcher off it",
         %{conn: conn, researcher: researcher, admin: admin, project: project} = context do
      %{advert: advert, pool: pool} = create_advert(researcher, project)
      :ok = Pool.Public.add_researcher(pool, researcher, admin)
      view = open(conn, ~m"/advert/#{advert.id}/content", context.branch)
      publish(view)
      assert reasons(view) == [License.Reason.text({:no_license, :publish})]

      :ok = Pool.Public.remove_researcher(pool, researcher, admin)

      assert reasons(view) == [
               License.Reason.text({:no_license, :publish}),
               License.Reason.text({:not_on_researcher_list, pool})
             ]
    end
  end

  defp create_advert(researcher, project) do
    advert = Advert.Factories.create_advert(researcher, :accepted, 1)
    put_in_project(project, advert_id: advert.id)
    %{advert: advert, pool: Pool.Public.get_by_submission!(advert.submission, [:org])}
  end

  defp put_in_project(%{root_id: root_id}, item) do
    Repo.insert!(
      struct!(Project.ItemModel, [name: "Item", project_path: [], node_id: root_id] ++ item)
    )
  end

  defp in_30_days, do: Date.add(Date.utc_today(), 30)

  defp create_study(%{researcher: researcher, admin: admin}) do
    :ok = Pool.Public.add_researcher(Pool.Assembly.get_or_create_panl(), researcher, admin)
    {:ok, %{project: project}} = Project.Assembly.create("Project", researcher, :empty)

    {:ok, %{project_item: %{assignment_id: assignment_id}}} =
      Project.Assembly.create_item(:questionnaire, "Study", project.root, researcher)

    %{project: project, study: Assignment.Public.get!(assignment_id)}
  end

  defp give_publish(researcher, admin) do
    {:ok, license} =
      License.Public.grant(researcher, :publish, Date.add(Date.utc_today(), 30), admin)

    license
  end

  defp open(conn, path) do
    {:ok, view, _html} =
      conn
      |> put_connect_params(%{"viewport" => %{"width" => 1280, "height" => 800}})
      |> live(path)

    view
  end

  # The advert and the leaderboard here sit in no project, so the page gets its branch from the test.
  defp open(conn, path, branch) do
    with_mock Project.LiveHook,
      on_mount: fn _live_view_module, _params, _session, socket ->
        {:cont, socket |> assign(branch: branch)}
      end do
      open(conn, path)
    end
  end

  # The publish button sends this event; sent directly, as a crafted event would be.
  defp publish(view), do: render_click(view, "action_click", %{"item" => "publish"})

  defp reasons(view) do
    view
    |> render()
    |> Floki.parse_document!()
    |> Floki.find(@reason)
    |> Enum.map(&(&1 |> Floki.text() |> String.trim()))
  end
end
