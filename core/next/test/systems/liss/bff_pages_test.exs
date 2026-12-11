defmodule Next.Systems.Liss.BFFPagesTest do
  @moduledoc """
  The app's Home, the LISS panel page and its helpdesk, as `/bff/page/*` sends them, for a
  LISS member (the `liss` profile) and for a user without a profile.
  """
  use NextWeb.ConnCase, async: true

  alias Mica.Repo
  alias Next.Systems.Liss
  alias Next.Systems.Profile
  alias Systems.Account
  alias Systems.Assignment
  alias Systems.Crew

  setup :login_as_member

  defp page(conn, path), do: conn |> get(path) |> json_response(200)

  defp blocks(%{"blocks" => blocks}),
    do: for(%{"id" => id, "type" => type, "props" => props} <- blocks, do: {id, type, props})

  defp ids(page), do: for({id, _type, _props} <- blocks(page), do: id)

  # A published study the user is a participant of, as the LISS CSV import makes them.
  defp questionnaire(user, title, opts \\ []) do
    assignment =
      Assignment.Factories.create_assignment(31, 1, Keyword.get(opts, :status, :online))
      |> Repo.preload([:info, :crew])

    Repo.update!(Ecto.Changeset.change(assignment.info, title: title))
    {:ok, %{member: member}} = Assignment.Public.add_participant!(assignment, user)

    # Finished: a completed task; started: one completed and one still pending.
    for {status, n} <- tasks(opts) do
      Crew.Factories.create_task(assignment.crew, member, ["task", "#{assignment.id}", "#{n}"],
        status: status
      )
    end

    assignment
  end

  defp tasks(opts) do
    cond do
      opts[:finished] -> [{:completed, 1}]
      opts[:started] -> [{:completed, 1}, {:pending, 2}]
      true -> []
    end
  end

  describe "a LISS member" do
    setup %{user: user} do
      Account.Public.add_profile(user, Liss.Public.profile())
      :ok
    end

    test "a questionnaire with a task still to do stays available", %{conn: conn, user: user} do
      %{id: started} = questionnaire(user, "Persoonlijke eigenschappen", started: true)
      questionnaire(user, "Verwachtingen voor de economie", finished: true)

      assert ["available/assignment/#{started}"] ==
               for(
                 {"available/assignment/" <> _ = id, _, _} <- blocks(page(conn, "/bff/page/home")),
                 do: id
               )
    end

    test "Home: the hero, the link to the panel, Welkom and the questionnaires to start, the most recent first",
         %{conn: conn, user: user} do
      %{id: older} = questionnaire(user, "Gezondheid en dagelijks leven")
      %{id: newer} = questionnaire(user, "Persoonlijke eigenschappen")
      questionnaire(user, "Verwachtingen voor de economie", finished: true)
      questionnaire(user, "Not published yet", status: :concept)

      assert [
               {"hero", "image",
                %{"image_url" => "/images/liss/next_hero.png", "placement" => "hero"}},
               {"panel/liss", "section",
                %{
                  "title" => "LISS panel",
                  "to" => "/bff/page/panel?panel=liss",
                  "image_url" => "/images/liss/logo.png",
                  "style" => "card"
                }},
               {"welcome", "section", %{"title" => "Welcome"}},
               {"contribute", "section",
                %{
                  "title" => "Contribute to research",
                  "body" => "These studies are ready for you."
                }},
               {"available/assignment/" <> _, "section",
                %{
                  "title" => "Persoonlijke eigenschappen",
                  "to" => newer_to,
                  "image_url" => "/images/liss/logo.png",
                  "style" => "tinted"
                }},
               {"available/assignment/" <> _, "section",
                %{"title" => "Gezondheid en dagelijks leven", "to" => older_to}}
             ] = blocks(page(conn, "/bff/page/home"))

      assert {newer_to, older_to} == {"/assignment/#{newer}", "/assignment/#{older}"}
    end

    test "Home without questionnaires to start says so, with the illustration", %{
      conn: conn,
      user: user
    } do
      questionnaire(user, "Verwachtingen voor de economie", finished: true)

      home = page(conn, "/bff/page/home")

      assert ids(home) == ["hero", "panel/liss", "welcome", "contribute", "contribute-empty"]

      assert [
               _,
               _,
               _,
               {_, _, %{"body" => "There are no studies ready for you at the moment."}},
               _
             ] =
               blocks(home)
    end

    test "the panel page: its title, the helpdesk in a sheet, the questionnaires to start and the finished ones",
         %{conn: conn, user: user} do
      %{id: available} = questionnaire(user, "Persoonlijke eigenschappen")
      %{id: finished} = questionnaire(user, "Verwachtingen voor de economie", finished: true)

      assert [
               {"title", "page_title",
                %{"title" => "LISS panel", "image_url" => "/images/liss/logo.png"}},
               {"helpdesk", "section",
                %{
                  "title" => "Helpdesk",
                  "to" => "/bff/page/helpdesk?panel=liss",
                  "style" => "card",
                  "present" => "sheet"
                }},
               {"available", "section", %{"title" => "Available", "count" => 1}},
               {"available/assignment/" <> _, "section", available_props},
               {"finished", "section", %{"title" => "Completed", "count" => 1}},
               {"finished/assignment/" <> _, "section", finished_props}
             ] = blocks(page(conn, "/bff/page/panel?panel=liss"))

      # On the panel page the questionnaires have no logo; a finished one opens nothing.
      assert available_props == %{
               "title" => "Persoonlijke eigenschappen",
               "to" => "/assignment/#{available}",
               "style" => "tinted"
             }

      assert finished_props == %{"title" => "Verwachtingen voor de economie", "style" => "muted"}
      assert finished > available
    end

    test "the empty panel page says there is nothing to start or finished", %{conn: conn} do
      panel = page(conn, "/bff/page/panel?panel=liss")

      assert ids(panel) == ["title", "helpdesk", "available", "available-empty", "finished"]

      assert [_, _, {_, _, %{"count" => 0}}, _, {_, _, %{"count" => 0, "body" => none}}] =
               blocks(panel)

      assert none == "You haven't completed any studies yet."
    end

    test "the helpdesk: email and phone open the mail and phone app; the opening hours",
         %{conn: conn} do
      assert [
               {"contact", "section", %{"title" => "Contact the helpdesk"}},
               {"email", "section",
                %{"title" => "info@lisspanel.nl", "to" => "mailto:info@lisspanel.nl"}},
               {"phone", "section",
                %{"title" => "0800 – 023 14 15 (free)", "to" => "tel:08000231415"}},
               {"hours", "section",
                %{"title" => "Opening hours", "body" => "Monday to Friday\n" <> _}}
             ] = blocks(page(conn, "/bff/page/helpdesk?panel=liss"))
    end

    test "another panel's pages are empty", %{conn: conn} do
      for path <- ["/bff/page/panel?panel=other", "/bff/page/panel", "/bff/page/helpdesk"] do
        assert %{"blocks" => [], "markup" => []} = page(conn, path)
      end
    end

    # The BFF pipeline puts the locale (Cldr.Plug.PutLocale); the test session pins English.
    test "the copy follows the locale", %{user: user} do
      Gettext.put_locale(MicaWeb.Gettext, "nl")
      user = Account.Public.get_user!(user.id)

      assert {[_, _, %{title: "Welkom"}, contribute, _], []} =
               Profile.HomeBFFPage.view_model(user, %{})

      assert %{
               title: "Draag bij aan onderzoek",
               body: "Op dit moment staan er nog geen onderzoeken voor je klaar."
             } = contribute
    end
  end

  describe "a user without a profile" do
    test "Home: the hero, a notice that the app is for the LISS panel only, Welkom and no questionnaires",
         %{conn: conn, user: user} do
      questionnaire(user, "Persoonlijke eigenschappen")

      assert [
               {"hero", "image", _},
               {"not-yet", "next_best_action",
                %{"title" => "Not quite yet", "body" => "For now, the app is only used" <> _}},
               {"welcome", "section", _},
               {"contribute", "section",
                %{"body" => "There are no studies ready for you at the moment."}},
               {"contribute-empty", "image", %{"image_url" => "/images/liss/no_studies.png"}}
             ] = blocks(page(conn, "/bff/page/home"))
    end

    test "the panel page is empty", %{conn: conn, user: user} do
      questionnaire(user, "Persoonlijke eigenschappen")

      assert %{"blocks" => []} = page(conn, "/bff/page/panel?panel=liss")
    end
  end
end
