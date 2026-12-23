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

  defp add_survey_host(org, name, key, identity_provider \\ "centerdata") do
    %Alliance.Model{org: org}
    |> Alliance.Model.changeset(%{
      name: name,
      key: key,
      identity_provider: identity_provider,
      launch_url: "https://quest.example.org/launch",
      audience: "https://#{name |> String.downcase() |> String.replace(" ", "-")}.example.org",
      issuer: "https://#{name |> String.downcase() |> String.replace(" ", "-")}.example.org",
      result_jwks_url: "https://quest.example.org/.well-known/jwks.json"
    })
    |> Repo.insert!()
  end

  test "with the test survey host in the Eyra organisation, the researcher is its member without projects" do
    %{id: eyra_id} = eyra = eyra()
    Repo.delete_all(from(a in Alliance.Model, where: a.org_id == ^eyra_id))
    add_survey_host(eyra, "Any internal name", "eyra-reference")

    first = PanelFixtures.setup(@password)
    researcher = Account.Public.get_user_by_email(first.panel_researcher_email)
    {:ok, _} = Project.Assembly.create("A study of an earlier run", researcher, :empty)

    assert PanelFixtures.setup(@password) == first
    assert Org.Public.member?(eyra, researcher)
    assert [] = Project.Public.list_owned_projects(researcher)
  end

  # A real panel's survey host never gets the E2E import, whatever it is named.
  test "without the test survey host in the Eyra organisation, provides nothing and makes no account" do
    %{id: eyra_id} = eyra = eyra()
    Repo.delete_all(from(a in Alliance.Model, where: a.org_id == ^eyra_id))
    add_survey_host(eyra, "Test survey host", "centerdata-quest")

    assert PanelFixtures.setup(@password) == %{}
    refute Account.Public.get_user_by_email("e2e-panel-researcher@example.org")
  end
end
