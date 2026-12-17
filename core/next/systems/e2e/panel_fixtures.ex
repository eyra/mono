defmodule Next.Frameworks.E2E.PanelFixtures do
  @moduledoc """
  The researcher of the E2E spec for a panel's CSV import (UC-SENSE-12).

  The import needs a questionnaire at a survey host (an Alliance) of an
  organisation the researcher is a member of, and the Eyra study template
  needs the Eyra organisation (identifier `eyra`). Where the Eyra
  organisation has a survey host, as on dev, the researcher becomes its member
  and starts without projects. Elsewhere `setup/1` returns no fixtures and the
  spec skips.
  """

  import Ecto.Query, only: [from: 2]

  require Logger

  alias Mica.Repo
  alias Systems.Account
  alias Systems.Alliance
  alias Systems.Org
  alias Systems.Project

  @researcher_email "e2e-panel-researcher@example.org"
  @eyra ["eyra"]

  @doc "Resets the researcher and returns what the spec needs, or nothing (see the moduledoc)."
  def setup(password) do
    with %Org.NodeModel{} = eyra <- Org.Public.get_node(@eyra),
         %Alliance.Model{} = host <- survey_host(eyra) do
      researcher = get_or_create_researcher!(password)
      :ok = Org.Public.add_member(eyra, researcher)

      for project <- Project.Public.list_owned_projects(researcher, preload: [:auth_node]),
          do: Project.Assembly.delete(project)

      %{panel_researcher_email: researcher.email, survey_host_id: host.id}
    else
      nil ->
        Logger.info("[E2E] No survey host in the Eyra organisation: no panel fixtures")
        %{}
    end
  rescue
    error ->
      Logger.error("[E2E] Panel fixtures failed: #{Exception.message(error)}")
      %{}
  end

  defp survey_host(%Org.NodeModel{id: org_id}) do
    from(a in Alliance.Model, where: a.org_id == ^org_id, order_by: a.id, limit: 1)
    |> Repo.one()
  end

  defp get_or_create_researcher!(password) do
    case Account.Public.get_user_by_email(@researcher_email) do
      nil ->
        Mica.Factories.insert!(:member, %{
          email: @researcher_email,
          password: password,
          creator: true,
          confirmed_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
        })

      user ->
        user
    end
  end
end
