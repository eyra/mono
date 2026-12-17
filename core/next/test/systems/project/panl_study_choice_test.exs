defmodule Next.Systems.Project.PanlStudyChoiceTest do
  @moduledoc """
  UC-LINK-05: only researchers on the Panl pool's researcher list see and choose
  "Panl study" (the questionnaire template) in a project's create dialog, and
  `Project.Assembly.create_item/4` refuses it for everyone else.
  """

  use NextWeb.ConnCase, async: false
  use Mica.FeatureFlags.Test
  import Phoenix.LiveViewTest

  alias Mica.Factories
  alias Systems.Assignment
  alias Systems.Pool
  alias Systems.Project

  @panl_study "[data-testid='selector-item-questionnaire']"
  @data_donation "[data-testid='selector-item-data_donation']"
  @create_button "[data-testid='create-item-button']"

  setup :login_as_creator

  setup %{user: researcher} do
    set_feature_flag(:panl, true)
    pool = Pool.Assembly.get_or_create_panl()
    pool_manager = Factories.insert!(:admin)
    {:ok, %{project: project}} = Project.Assembly.create("Project", researcher, :empty)
    project = Mica.Repo.preload(project, :root)

    %{pool: pool, pool_manager: pool_manager, root: project.root}
  end

  describe "the create dialog" do
    test "shows Panl study to a researcher on the list, who creates a study from it", ctx do
      put_on_list(ctx)
      view = open_dialog(ctx)

      assert has_element?(view, @panl_study, "Panl study")

      view |> element(@panl_study) |> render_click()
      view |> element(@create_button) |> render_click()

      assert [%{assignment: %{special: :questionnaire}}] = items(ctx)
    end

    test "leaves Panl study out for a researcher not on the list, with every other template",
         ctx do
      view = open_dialog(ctx)

      refute has_element?(view, @panl_study)
      assert has_element?(view, @data_donation)
    end

    test "leaves Panl study out for a manager of the pool who isn't on the list", ctx do
      :ok = Systems.Org.Public.assign_owner(Mica.Repo.preload(ctx.pool, :org).org, ctx.user)
      assert Pool.Public.can_manage?(ctx.pool, ctx.user)

      refute has_element?(open_dialog(ctx), @panl_study)
    end

    test "shows Panl study at the next opening after an invite, and hides it after a removal",
         ctx do
      refute has_element?(open_dialog(ctx), @panl_study)

      put_on_list(ctx)
      assert has_element?(open_dialog(ctx), @panl_study)

      :ok = Pool.Public.remove_researcher(ctx.pool, ctx.user, ctx.pool_manager)
      refute has_element?(open_dialog(ctx), @panl_study)
    end

    test "leaves Panl study out for everyone while :panl is off", ctx do
      put_on_list(ctx)
      set_feature_flag(:panl, false)

      view = open_dialog(ctx)

      refute has_element?(view, @panl_study)
      assert has_element?(view, @data_donation)
    end

    test "a crafted select of Panl study is ignored and creates no Panl study", ctx do
      view = open_dialog(ctx)

      view |> element(@data_donation) |> render_click()
      # The selector component: the innermost one around the template entries
      view
      |> with_target(
        "[data-phx-component]:has(#{@data_donation}):not(:has([data-phx-component] #{@data_donation}))"
      )
      |> render_click("toggle", %{"item" => "questionnaire"})

      view |> element(@create_button) |> render_click()

      # The selector ignores an id it didn't render, so Data donation stays chosen
      assert Process.alive?(view.pid)
      assert [%{assignment: %{special: :data_donation}}] = items(ctx)
    end

    test "Create with nothing chosen creates nothing and keeps the dialog open", ctx do
      view = open_dialog(ctx)

      view |> element(@create_button) |> render_click()

      assert Process.alive?(view.pid)
      assert has_element?(view, @create_button)
      assert items(ctx) == []
    end

    test "a researcher removed while the dialog is open creates nothing and sees it gone", ctx do
      put_on_list(ctx)
      view = open_dialog(ctx)
      view |> element(@panl_study) |> render_click()

      :ok = Pool.Public.remove_researcher(ctx.pool, ctx.user, ctx.pool_manager)
      view |> element(@create_button) |> render_click()

      assert items(ctx) == []
      assert render(view) =~ "Something went wrong"
      refute has_element?(view, @panl_study)
      assert has_element?(view, @data_donation)
    end

    test "shows Panl study to a system admin only when on the list", ctx do
      admin = ctx.pool_manager |> Ecto.Changeset.change(creator: true) |> Mica.Repo.update!()
      {:ok, conn: conn, user: _} = login(admin, %{conn: Phoenix.ConnTest.recycle(ctx.conn)})
      {:ok, %{project: project}} = Project.Assembly.create("Project", admin, :empty)
      admin_ctx = %{conn: conn, root: Mica.Repo.preload(project, :root).root}

      view = open_dialog(admin_ctx)
      refute has_element?(view, @panl_study)
      assert has_element?(view, @data_donation)

      assert {:error, :not_allowed} =
               Project.Assembly.create_item(:questionnaire, "Study", admin_ctx.root, admin)

      :ok = Pool.Public.add_researcher(ctx.pool, admin, admin)
      assert has_element?(open_dialog(admin_ctx), @panl_study)
    end
  end

  describe "archiving" do
    setup ctx do
      put_on_list(ctx)

      {:ok, %{project_item: %{assignment_id: assignment_id}}} =
        Project.Assembly.create_item(:questionnaire, "Study", ctx.root, ctx.user)

      %{assignment_id: assignment_id}
    end

    test "an archived Panl pool hides Panl study from researchers on its list", ctx do
      ctx.pool |> Pool.Model.change(%{archived: true}) |> Mica.Repo.update!()

      assert_hidden_and_study_kept(ctx)
    end

    test "a Panl pool in an archived organisation hides Panl study from researchers on its list",
         ctx do
      {:ok, _} = Systems.Org.Public.archive(Mica.Repo.preload(ctx.pool, :org).org)

      assert_hidden_and_study_kept(ctx)
    end

    test "restoring the organisation shows Panl study again", ctx do
      org = Mica.Repo.preload(ctx.pool, :org).org
      {:ok, archived} = Systems.Org.Public.archive(org)
      {:ok, _} = Systems.Org.Public.restore(archived)

      assert has_element?(open_dialog(ctx), @panl_study)
    end
  end

  defp assert_hidden_and_study_kept(ctx) do
    view = open_dialog(ctx)

    refute has_element?(view, @panl_study)
    assert has_element?(view, @data_donation)

    assert {:error, :not_allowed} =
             Project.Assembly.create_item(:questionnaire, "Study 2", ctx.root, ctx.user)

    # The study made before archiving stays, and stays a Panl study
    assert [%{assignment_id: assignment_id}] = items(ctx)
    assert assignment_id == ctx.assignment_id

    assert %Assignment.RuntimeConfig{pool: :panl} =
             assignment_id |> Assignment.Public.get!() |> Assignment.Private.runtime_config()
  end

  describe "Project.Assembly.create_item/4" do
    test "refuses Panl study for a researcher not on the list", ctx do
      assert {:error, :not_allowed} =
               Project.Assembly.create_item(:questionnaire, "Study", ctx.root, ctx.user)

      assert items(ctx) == []
    end

    test "refuses Panl study while :panl is off, also for a researcher on the list", ctx do
      put_on_list(ctx)
      set_feature_flag(:panl, false)

      assert {:error, :not_allowed} =
               Project.Assembly.create_item(:questionnaire, "Study", ctx.root, ctx.user)
    end

    test "a study made before the researcher's removal stays a Panl study", ctx do
      put_on_list(ctx)

      {:ok, %{project_item: %{assignment_id: assignment_id}}} =
        Project.Assembly.create_item(:questionnaire, "Study", ctx.root, ctx.user)

      :ok = Pool.Public.remove_researcher(ctx.pool, ctx.user, ctx.pool_manager)

      assert %Assignment.RuntimeConfig{pool: :panl} =
               assignment_id |> Assignment.Public.get!() |> Assignment.Private.runtime_config()
    end
  end

  defp put_on_list(%{pool: pool, user: user, pool_manager: pool_manager}) do
    :ok = Pool.Public.add_researcher(pool, user, pool_manager)
  end

  defp open_dialog(%{conn: conn, root: root}) do
    {:ok, view, _html} = live(conn, "/project/node/#{root.id}")
    # The button has an empty phx-target, which the browser sends to the
    # component around it and LiveViewTest can't click: target that component.
    view
    |> with_target(
      "[data-phx-component]:has([data-testid='create-first-item-button'], [data-testid='add-item-button'])"
    )
    |> render_click("create_item", %{})

    view
  end

  defp items(%{root: root}) do
    root.id
    |> Project.Public.get_node!(Project.NodeModel.preload_graph(:down))
    |> Map.fetch!(:items)
    |> Enum.filter(& &1.assignment_id)
  end
end
