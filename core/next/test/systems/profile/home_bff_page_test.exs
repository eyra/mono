defmodule Next.Systems.Profile.HomeBFFPageTest do
  @moduledoc """
  The app's Home as `/bff/page/home` sends it, for the `eyra` profile and for a user with
  both `liss` and `eyra`. `Next.Systems.Liss.BFFPagesTest` covers `liss` alone and no profile.
  """
  use NextWeb.ConnCase, async: true

  alias Mica.Repo
  alias Systems.Account
  alias Systems.Assignment

  setup :login_as_member

  defp home(conn) do
    %{"blocks" => blocks} = conn |> get("/bff/page/home") |> json_response(200)
    for %{"id" => id, "props" => props} <- blocks, do: {id, props}
  end

  # A published study the user is a participant of, with no task done yet.
  defp questionnaire(user, title) do
    assignment = Assignment.Factories.create_assignment(31, 1, :online) |> Repo.preload([:info])
    Repo.update!(Ecto.Changeset.change(assignment.info, title: title))
    {:ok, _} = Assignment.Public.add_participant!(assignment, user)
    assignment
  end

  test "eyra: the hero, Welkom and the studies to start, without a panel or the LISS logo",
       %{conn: conn, user: user} do
    Account.Public.add_profile(user, "eyra")
    %{id: id} = questionnaire(user, "Persoonlijke eigenschappen")

    assert [
             {"hero", _},
             {"welcome", _},
             {"contribute", _},
             {"available/assignment/" <> _, props}
           ] = home(conn)

    assert props["to"] == "/assignment/#{id}"
    refute Map.has_key?(props, "image_url")
  end

  test "liss and eyra: the LISS panel link, and each study once, with the LISS logo",
       %{conn: conn, user: user} do
    Account.Public.add_profile(user, "eyra")
    Account.Public.add_profile(user, "liss")
    questionnaire(user, "Persoonlijke eigenschappen")

    assert [
             {"hero", _},
             {"panel/liss", _},
             {"welcome", _},
             {"contribute", _},
             {"available/assignment/" <> _, %{"image_url" => "/images/liss/logo.png"}}
           ] = home(conn)
  end
end
