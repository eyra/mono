defmodule Next.Systems.Study.ContentPageTest do
  @moduledoc """
  The workflow library on an assignment's CMS page (`Systems.Assignment.ContentPage`): only
  the study templates offer survey-host blocks, each its own.
  """
  # The Eyra organisation's identifier is unique, and the migrations seed it
  use NextWeb.ConnCase, async: false
  use Mica.FeatureFlags.Test
  import Phoenix.LiveViewTest
  import Systems.Alliance.Factories, only: [insert_alliance: 3]

  alias Mica.Factories
  alias Mica.Repo
  alias Systems.Account.Auth.Centerdata
  alias Systems.Org
  alias Systems.Pool
  alias Systems.Project

  setup :login_as_creator

  setup %{user: researcher} do
    set_feature_flag(:probe, true)

    # In the Audience of every template: the Panl list, Centerdata's sign-in, the Eyra
    # organisation
    pool_manager = Factories.insert!(:admin)
    :ok = Pool.Public.add_researcher(Pool.Assembly.get_or_create_panl(), researcher, pool_manager)
    Repo.insert!(%Centerdata.UserModel{user: researcher, sub: "sub-#{researcher.id}"})

    eyra =
      Org.Public.get_node(["eyra"]) || Factories.insert!(:org_node, %{identifier: ["eyra"]})

    :ok = Org.Public.add_member(eyra, researcher)

    # A member of an organisation with the survey hosts both study templates name
    panel = Factories.insert!(:org_node, %{identifier: ["panel", "#{System.unique_integer()}"]})
    quest = insert_alliance(panel, "Quest", %{key: "centerdata-quest"})
    test_host = insert_alliance(panel, "Test", %{key: "eyra-reference"})
    :ok = Org.Public.add_member(panel, researcher)

    {:ok, %{project: project}} = Project.Assembly.create("Project", researcher, :empty)
    %{root: project.root, hosts: %{centerdata_study: quest, eyra_study: test_host}}
  end

  defp workflow_html(conn, root, researcher, template) do
    {:ok, %{project_item: %{assignment_id: id}}} =
      Project.Assembly.create_item(template, "Study", root, researcher)

    {:ok, _view, html} =
      conn
      |> put_connect_params(%{"viewport" => %{"width" => 1280, "height" => 800}})
      |> live(~m"/assignment/#{id}/content?tab=workflow")

    html
  end

  test "each study template offers the block of its own survey host", %{
    conn: conn,
    user: user,
    root: root,
    hosts: hosts
  } do
    for {template, host} <- hosts do
      html = workflow_html(conn, root, user, template)

      assert html =~ "library-item-alliance_questionnaire_#{host.id}", inspect(template)

      for {_other, other_host} <- hosts, other_host.id != host.id do
        refute html =~ "library-item-alliance_questionnaire_#{other_host.id}", inspect(template)
      end

      assert html =~ "library-item-questionnaire", inspect(template)
    end
  end

  test "the Questionnaire, Data donation and Probe templates don't", %{
    conn: conn,
    user: user,
    root: root
  } do
    for template <- [:questionnaire, :data_donation, :probe] do
      html = workflow_html(conn, root, user, template)

      assert html =~ "library-item-", inspect(template)
      refute html =~ "library-item-alliance_questionnaire_", inspect(template)
    end
  end
end
