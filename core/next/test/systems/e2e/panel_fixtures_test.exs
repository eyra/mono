defmodule Next.Systems.E2E.PanelFixturesTest do
  # The Eyra organisation's identifier is unique.
  use Mica.DataCase, async: false

  import Ecto.Query, only: [from: 2]

  alias Next.Frameworks.E2E.PanelFixtures
  alias Systems.Account
  alias Systems.Alliance
  alias Systems.Org
  alias Systems.Project

  @password "E2ETestPassword123!"

  defp eyra do
    Org.Public.get_node(["eyra"]) || Mica.Factories.insert!(:org_node, %{identifier: ["eyra"]})
  end

  defp add_survey_host(org) do
    %Alliance.Model{org: org}
    |> Alliance.Model.changeset(%{
      name: "Quest",
      identity_provider: "centerdata",
      launch_url: "https://quest.example.org/launch",
      audience: "https://quest-e2e.example.org",
      issuer: "https://quest-e2e.example.org",
      result_jwks_url: "https://quest.example.org/.well-known/jwks.json"
    })
    |> Repo.insert!()
  end

  test "with a survey host in the Eyra organisation, the researcher is its member without projects" do
    eyra = eyra()
    add_survey_host(eyra)

    first = PanelFixtures.setup(@password)
    researcher = Account.Public.get_user_by_email(first.panel_researcher_email)
    {:ok, _} = Project.Assembly.create("A study of an earlier run", researcher, :empty)

    assert PanelFixtures.setup(@password) == first
    assert Org.Public.member?(eyra, researcher)
    assert [] = Project.Public.list_owned_projects(researcher)
  end

  test "without a survey host in the Eyra organisation, provides nothing and makes no account" do
    %{id: eyra_id} = eyra()
    Repo.delete_all(from(a in Alliance.Model, where: a.org_id == ^eyra_id))

    assert PanelFixtures.setup(@password) == %{}
    refute Account.Public.get_user_by_email("e2e-panel-researcher@example.org")
  end
end
