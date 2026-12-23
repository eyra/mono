defmodule Next.Frameworks.E2E.PanelFixtures do
  @moduledoc """
  The researcher of the E2E spec for a panel's CSV import (UC-SENSE-12).

  The import needs a questionnaire at a panel's survey host (an Alliance with a
  panel sign-in, `Account.Auth.Methods.expose_sub_methods/0`) of an organisation
  the researcher is a member of, and the Eyra study template needs the Eyra
  organisation (identifier `eyra`). Only Eyra's test survey host counts, the
  Alliance with key `eyra-reference` that the Eyra study's "Questionnaire (test)"
  block offers, so the spec never imports into a real panel. Where the Eyra organisation has it, the researcher becomes its member
  and starts without projects; elsewhere `setup/1` returns no fixtures and the
  spec skips.
  """

  import Ecto.Query, only: [from: 2]

  require Logger

  alias Mica.Repo
  alias Systems.Account
  alias Systems.Account.Auth.Methods
  alias Systems.Alliance
  alias Systems.Org
  alias Systems.Project

  @researcher_email "e2e-panel-researcher@example.org"
  @eyra ["eyra"]
  @survey_host_key "eyra-reference"

  @doc """
  Resets the researcher and returns what the spec needs, or nothing (see the
  moduledoc). A reset that fails returns `panel_fixture_error`, so the spec
  fails instead of skipping, while the other E2E specs keep their fixtures.
  """
  def setup(password) do
    with %Org.NodeModel{} = eyra <- Org.Public.get_node(@eyra),
         %Alliance.Model{} = host <- test_survey_host(eyra) do
      reset!(eyra, host, password)
    else
      nil ->
        Logger.info(
          "[E2E] No Alliance with key #{@survey_host_key} and a panel sign-in in the Eyra organisation: no panel fixtures"
        )

        %{}
    end
  rescue
    error ->
      Logger.error("[E2E] Panel fixtures failed: #{Exception.message(error)}")
      %{panel_fixture_error: Exception.message(error)}
  end

  defp reset!(eyra, host, password) do
    researcher = get_or_create_researcher!(password)
    :ok = Org.Public.add_member(eyra, researcher)

    for project <- Project.Public.list_owned_projects(researcher, preload: [:auth_node]),
        do: Project.Assembly.delete(project)

    %{panel_researcher_email: researcher.email, survey_host_id: host.id}
  end

  defp test_survey_host(%Org.NodeModel{id: org_id}) do
    panel_providers = Enum.map(Methods.expose_sub_methods(), &Atom.to_string/1)

    from(a in Alliance.Model,
      where:
        a.org_id == ^org_id and a.key == @survey_host_key and
          a.identity_provider in ^panel_providers,
      order_by: a.id,
      limit: 1
    )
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
