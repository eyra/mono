defmodule NextWeb.Features.ReferenceSurveyHostTest do
  @moduledoc """
  The panel contract end to end, against Next's reference survey host
  (`next/test/support/reference_survey_host`): the participant signs in through the host,
  starts a questionnaire task, answers at the host and comes back with a result, which
  the host also sends to Next's webhook.

  Next has no generic panel sign-in yet, so the host signs in through Centerdata's,
  pointed at the host.
  """
  use NextWeb.FeatureCase

  import Ecto.Query

  alias Next.ReferenceSurveyHost
  alias Systems.Account.Auth.Centerdata
  alias Systems.Account.Auth.SigningKey
  alias Systems.Alliance
  alias Systems.Assignment
  alias Systems.Crew

  @sub "member-12345"
  @email "jan@example.org"
  @client_secret "reference-host-secret"

  setup do
    signing_key = Mica.Env.get(SigningKey)
    Mica.Env.put(SigningKey, keys: [SigningKey.generate().private_key_pem])

    next = NextWeb.Endpoint.url()
    redirect_uri = next <> "/auth/centerdata/callback"

    {:ok, host} =
      ReferenceSurveyHost.start(
        next_issuer: next,
        client_id: "next",
        client_secret: @client_secret,
        redirect_uri: redirect_uri,
        closed: ["closed"],
        retry_for: 0
      )

    centerdata = Application.fetch_env!(:mica, Centerdata)

    Application.put_env(
      :mica,
      Centerdata,
      Keyword.merge(centerdata,
        base_url: host.url,
        client_id: "next",
        client_secret: @client_secret,
        redirect_uri: redirect_uri
      )
    )

    on_exit(fn ->
      ReferenceSurveyHost.stop(host)
      Application.put_env(:mica, Centerdata, centerdata)
      Mica.Env.put(SigningKey, signing_key)
    end)

    %{host: host, alliance: insert_alliance(host)}
  end

  @start "a[href^='/alliance/launch/']"

  @tag :feature
  feature "a participant completes a questionnaire at the host", %{
    session: session,
    host: host,
    alliance: alliance
  } do
    %{assignment: assignment} = enroll(alliance, "q1")

    session
    |> sign_in_at_host()
    |> start_task(assignment)
    |> answer("host-complete")
    |> assert_back_at(assignment)
    |> assert_has(Query.css("[data-testid='finished-title']"))

    assert %{status: :completed} = task(assignment)

    assert [%{status: "completed", reason: nil, response: 204}] =
             ReferenceSurveyHost.deliveries(host)

    assert [{:completed, nil}] = results(assignment)
  end

  @tag :feature
  feature "a participant stops, starts again and is screened out", %{
    session: session,
    host: host,
    alliance: alliance
  } do
    %{assignment: assignment} = enroll(alliance, "q1")

    session
    |> sign_in_at_host()
    |> start_task(assignment)
    |> answer("host-stop")
    |> assert_back_at(assignment)

    assert %{status: :pending} = task(assignment)

    session
    |> start_task(assignment)
    |> answer("host-screenout")
    |> assert_back_at(assignment)
    |> assert_has(Query.css("[data-testid='finished-title']"))

    assert %{status: :unavailable} = task(assignment)

    assert [
             %{status: "incomplete", response: 204},
             %{status: "unavailable", reason: "screenout", response: 204}
           ] = ReferenceSurveyHost.deliveries(host)

    assert [{:incomplete, nil}, {:unavailable, "screenout"}] = results(assignment)
  end

  @tag :feature
  feature "the host returns a closed questionnaire as unavailable at once", %{
    session: session,
    host: host,
    alliance: alliance
  } do
    %{assignment: assignment} = enroll(alliance, "closed")

    session
    |> sign_in_at_host()
    |> start_task(assignment)
    |> assert_back_at(assignment)
    |> assert_has(Query.css("[data-testid='finished-title']"))

    assert %{status: :unavailable} = task(assignment)

    assert [%{status: "unavailable", reason: "closed", response: 204}] =
             ReferenceSurveyHost.deliveries(host)

    assert [{:unavailable, "closed"}] = results(assignment)
  end

  defp sign_in_at_host(session) do
    session
    |> visit("/auth/centerdata")
    |> fill_in(Query.css("[data-testid='host-sub']"), with: @sub)
    |> fill_in(Query.css("[data-testid='host-email']"), with: @email)
    |> click(Query.css("[data-testid='host-sign-in']"))
    |> assert_path_changed_from("/authorize")
  end

  defp start_task(session, %{id: id}) do
    session
    |> visit("/assignment/#{id}")
    |> assert_connected(@start)
    |> click(Query.css(@start))
  end

  defp answer(session, button) do
    session
    |> assert_has(Query.css("[data-testid='host-questionnaire']"))
    |> click(Query.css("[data-testid='#{button}']"))
  end

  # Next records the returned result and redirects to the assignment
  defp assert_back_at(session, %{id: id}, waits \\ 50) do
    cond do
      current_path(session) == "/assignment/#{id}" ->
        session

      waits > 0 ->
        Process.sleep(100)
        assert_back_at(session, %{id: id}, waits - 1)

      true ->
        flunk("Expected to be back at /assignment/#{id}, at #{current_path(session)}")
    end
  end

  defp task(%{crew: %{id: crew_id}}), do: Repo.get_by!(Crew.TaskModel, crew_id: crew_id)

  defp results(assignment) do
    %{id: task_id} = task(assignment)

    from(result in Alliance.ResultModel,
      join: launch in Alliance.LaunchModel,
      on: launch.id == result.launch_id,
      where: launch.task_id == ^task_id,
      order_by: result.id,
      select: {result.status, result.reason}
    )
    |> Repo.all()
  end

  defp insert_alliance(%ReferenceSurveyHost{url: url}) do
    org = Factories.insert!(:org_node, %{identifier: ["alliance", "reference"]})

    %Alliance.Model{org: org}
    |> Alliance.Model.changeset(%{
      name: "Reference survey host",
      identity_provider: "centerdata",
      launch_url: url <> "/launch",
      audience: url,
      issuer: url,
      result_jwks_url: url <> "/.well-known/jwks.json"
    })
    |> Repo.insert!()
  end

  # What a panel's CSV import will do: the member's user, with the panel's `sub`, as a
  # participant of an assignment whose questionnaire task is at the host
  defp enroll(alliance, questionnaire_id) do
    assignment = Assignment.Factories.create_questionnaire_assignment()
    [%{tool_ref: %{alliance_tool: tool}}] = assignment.workflow.items

    tool
    |> Ecto.Changeset.change(alliance_id: alliance.id, questionnaire_id: questionnaire_id)
    |> Repo.update!()

    user =
      Factories.insert!(:member, %{
        email: @email,
        confirmed_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
      })

    Repo.insert!(%Centerdata.UserModel{user: user, sub: @sub, email: @email})
    Assignment.Public.add_participant!(assignment, user)

    %{assignment: assignment, user: user, tool: tool}
  end
end
