defmodule MicaSaas.Systems.Assignment.ControllerTest do
  use MicaSaasWeb.ConnCase, async: true

  alias Systems.Assignment
  alias Systems.Crew
  alias Systems.Fund
  alias Systems.Workflow
  alias Systems.Monitor

  describe "invite member" do
    setup :login_as_member

    test "assignment not published shows a friendly 'not available' page", %{conn: conn} do
      %{id: id} = Assignment.Factories.create_assignment(31, 0, :offline)

      conn = get(conn, "/assignment/#{id}/invite")
      assert html_response(conn, 200) =~ "error-assignment_unavailable"
    end

    test "assignment published", %{conn: conn} do
      %{id: id} = Assignment.Factories.create_assignment(31, 0, :online)

      conn = get(conn, "/assignment/#{id}/invite")
      response = html_response(conn, 302)
      assert response =~ "href=\"/assignment/#{id}"
    end

    test "assignment not existing", %{conn: conn} do
      conn = get(conn, "/assignment/1/invite")
      assert redirected_to(conn) == "/not_found"
    end
  end

  describe "callback" do
    setup :login_as_member

    test "task removed by the researcher shows a friendly page", %{conn: conn} do
      %{workflow: workflow} = Assignment.Factories.create_assignment(31, 1, :online)
      %{items: [item]} = Mica.Repo.preload(workflow, :items)
      Mica.Repo.delete!(item)

      conn = get(conn, "/assignment/callback/#{item.id}")
      response = html_response(conn, 200)
      assert response =~ "error-task_unavailable"
      assert response =~ "This task was removed from the study"
    end

    test "a participant who is no member shows a friendly page", %{conn: conn} do
      %{workflow: workflow} = Assignment.Factories.create_assignment(31, 1, :online)
      %{items: [item]} = Mica.Repo.preload(workflow, :items)

      conn = get(conn, "/assignment/callback/#{item.id}")
      assert_participant_task_unavailable(conn)
    end

    test "a member without a task for the item shows a friendly page",
         %{conn: conn, user: user} do
      %{crew: crew, workflow: workflow} = Assignment.Factories.create_assignment(31, 1, :online)
      %{items: [item]} = Mica.Repo.preload(workflow, :items)
      Crew.Factories.create_member(crew, user)

      conn = get(conn, "/assignment/callback/#{item.id}")
      assert_participant_task_unavailable(conn)
    end

    test "an expired member shows that the task is no longer available to them",
         %{conn: conn, user: user} do
      %{crew: crew, workflow: workflow} =
        assignment = Assignment.Factories.create_assignment(31, 1, :online)

      %{items: [item]} = Mica.Repo.preload(workflow, :items)
      member = Crew.Factories.create_member(crew, user, %{expired: true})
      identifier = Assignment.Private.task_identifier(assignment, item, member)
      Crew.Factories.create_task(crew, member, identifier, expired: true)

      conn = get(conn, "/assignment/callback/#{item.id}")
      assert_participant_task_unavailable(conn)
    end

    test "a member with a task completes it and returns to the assignment",
         %{conn: conn, user: user} do
      %{id: id, crew: crew, workflow: workflow} =
        assignment = Assignment.Factories.create_assignment(31, 1, :online)

      %{items: [item]} = Mica.Repo.preload(workflow, :items)
      member = Crew.Factories.create_member(crew, user)
      identifier = Assignment.Private.task_identifier(assignment, item, member)
      task = Crew.Factories.create_task(crew, member, identifier)

      conn = get(conn, "/assignment/callback/#{item.id}")
      assert redirected_to(conn) == "/assignment/#{id}"
      assert %{status: :completed} = Crew.Public.get_task!(task.id)
    end

    test "a Dutch participant whose task was removed reads the page in Dutch", %{conn: conn} do
      %{workflow: workflow} = Assignment.Factories.create_assignment(31, 1, :online)
      %{items: [item]} = Mica.Repo.preload(workflow, :items)
      Mica.Repo.delete!(item)

      response =
        conn
        |> Plug.Conn.put_req_header("accept-language", "nl-NL,nl;q=0.9")
        |> get("/assignment/callback/#{item.id}")
        |> html_response(200)

      assert response =~ "error-task_unavailable"
      assert response =~ "Deze taak is niet meer beschikbaar"
      assert response =~ "Deze taak is uit de studie verwijderd."
      refute response =~ "This task was removed from the study"
    end

    test "a Dutch participant who no longer has the task reads the page in Dutch", %{conn: conn} do
      %{workflow: workflow} = Assignment.Factories.create_assignment(31, 1, :online)
      %{items: [item]} = Mica.Repo.preload(workflow, :items)

      response =
        conn
        |> Plug.Conn.put_req_header("accept-language", "nl-NL,nl;q=0.9")
        |> get("/assignment/callback/#{item.id}")
        |> html_response(200)

      assert response =~ "error-participant_task_unavailable"
      assert response =~ "Deze taak is niet meer beschikbaar voor jou"
      assert response =~ "Neem dan contact op met de onderzoeker die je heeft uitgenodigd."
      refute response =~ "This task is no longer available to you"
    end
  end

  describe "invite visitor" do
    for action <- ~w(invite apply join) do
      test "#{action} sends the visitor to the participant entry page", %{conn: conn} do
        %{id: id} = Assignment.Factories.create_assignment(31, 0, :online)
        path = "/assignment/#{id}/#{unquote(action)}"

        conn = get(conn, path)

        assert redirected_to(conn) == participant_entry(path)
        assert get_session(conn, :user_return_to) == path
      end
    end

    test "assignment not published", %{conn: conn} do
      %{id: id} = Assignment.Factories.create_assignment(31, 0, :offline)

      conn = get(conn, "/assignment/#{id}/invite")
      assert redirected_to(conn) == participant_entry("/assignment/#{id}/invite")
    end

    test "assignment not existing", %{conn: conn} do
      conn = get(conn, "/assignment/1/invite")
      assert redirected_to(conn) == participant_entry("/assignment/1/invite")
    end

    test "other assignment routes keep the generic sign-in page", %{conn: conn} do
      %{id: id} = Assignment.Factories.create_assignment(31, 0, :online)

      conn = get(conn, "/assignment/#{id}/content")
      assert redirected_to(conn) == Mica.SaaS.module().sign_in_page()
    end
  end

  describe "apply with budget capacity" do
    setup :login_as_member

    test "shows a friendly 'study is full' page when the budget cannot cover one more reward",
         %{conn: conn} do
      id = online_paid_assignment_id(6000)

      conn = get(conn, "/assignment/#{id}/apply")
      response = html_response(conn, 200)
      assert response =~ "error-assignment_full"
      assert response =~ "This study is full"
    end

    test "allows apply when the budget can cover one more reward", %{conn: conn} do
      id = online_paid_assignment_id(100)

      conn = get(conn, "/assignment/#{id}/apply")
      response = html_response(conn, 302)
      assert response =~ "href=\"/assignment/#{id}"
    end

    test "allows a participant who already joined to return when the budget is full",
         %{conn: conn} do
      id = online_paid_assignment_id(100)

      # Join while there is still capacity (reserves the reward).
      conn = get(conn, "/assignment/#{id}/apply")
      html_response(conn, 302)

      # Budget becomes full afterwards.
      assignment = Assignment.Public.get!(id, [:info])

      assignment.info
      |> Ecto.Changeset.change(subject_reward: 6000)
      |> Mica.Repo.update!()

      # The returning participant is not blocked.
      conn = get(conn, "/assignment/#{id}/apply")
      html_response(conn, 302)
    end
  end

  describe "progress report" do
    test "progress_headers/1, no tasks + consent" do
      assert Assignment.Controller.progress_headers([], true) == [
               "Participant",
               "Consent"
             ]
    end

    test "progress_headers/1, no tasks - consent" do
      assert Assignment.Controller.progress_headers([], false) == [
               "Participant"
             ]
    end

    test "progress_headers/1, 2 tasks + consent" do
      workflow = Workflow.Factories.create_workflow()

      workflow_items =
        ["Task 1", "Task 2"]
        |> Enum.map(&Factories.insert!(:workflow_item, %{workflow: workflow, title: &1}))

      assert [
               "Participant",
               "Consent",
               "Task 1",
               "Task 2"
             ] == Assignment.Controller.progress_headers(workflow_items, true)
    end

    test "progress_csv_data/6" do
      assignment =
        %{crew: crew, workflow: workflow} = Assignment.Factories.create_assignment(31, 0)

      workflow_items =
        [%{id: item_1_id}, %{id: item_2_id}] =
        ["Task 1", "Task 2"]
        |> Enum.map(&Factories.insert!(:workflow_item, %{workflow: workflow, title: &1}))

      participants = [
        %{user_id: 1, member_id: 1, public_id: 777, external_id: nil},
        %{user_id: 2, member_id: 2, public_id: 778, external_id: "external_id"},
        %{user_id: 3, member_id: 3, public_id: 779, external_id: nil}
      ]

      headers = ["Participant", "Consent", "Task 1", "Task 2"]
      signatures = [2]
      show_consent? = true

      Factories.insert!(:crew_task, %{
        identifier: ["item=#{item_1_id}", "member=1"],
        crew: crew,
        auth_node: %Mica.Authorization.Node{},
        started_at: ~N[2024-09-30 19:36:39],
        completed_at: ~N[2024-09-30 19:36:39],
        status: :rejected
      })

      Factories.insert!(:crew_task, %{
        identifier: ["item=#{item_2_id}", "member=1"],
        crew: crew,
        auth_node: %Mica.Authorization.Node{},
        started_at: ~N[2024-09-30 19:36:39],
        status: :pending
      })

      Factories.insert!(:crew_task, %{
        identifier: ["item=#{item_1_id}", "member=2"],
        crew: crew,
        auth_node: %Mica.Authorization.Node{},
        started_at: ~N[2024-09-30 19:36:39],
        completed_at: ~N[2024-09-30 19:36:39],
        status: :accepted
      })

      Factories.insert!(:crew_task, %{
        identifier: ["item=#{item_2_id}", "member=2"],
        crew: crew,
        auth_node: %Mica.Authorization.Node{},
        started_at: ~N[2024-09-30 19:36:39],
        completed_at: ~N[2024-09-30 19:36:39],
        status: :completed
      })

      Monitor.Factories.create_monitor_event_consent_declined(assignment, 3)

      csv_data =
        Assignment.Controller.progress_csv_data(
          assignment,
          headers,
          participants,
          workflow_items,
          signatures,
          show_consent?
        )

      assert [
               "Participant,Consent,Task 1,Task 2\r\n",
               "777,no,rejected,started\r\n",
               "external_id,yes,accepted,finished\r\n",
               "779,no,n/a,n/a\r\n"
             ] = csv_data
    end
  end

  describe "progress_csv_data/1 consent" do
    test "a participant who declined shows no after consent was switched off and on" do
      user = Factories.insert!(:member)

      assignment =
        Assignment.Factories.create_assignment_with_consent()
        |> Assignment.Factories.consent_since(120)
        |> Assignment.Factories.add_participant(user)

      Assignment.Factories.joined_since(assignment, user, 60)
      Assignment.Public.expire_member(assignment, user)

      assignment =
        assignment
        |> Assignment.Factories.switch_consent(:off)
        |> Assignment.Factories.switch_consent(:on)

      assert [_header, row] = Assignment.Controller.progress_csv_data(assignment)
      assert [_participant, "no" | _tasks] = row |> String.trim() |> String.split(",")
    end
  end

  describe "export progress report" do
    setup :login_as_member

    test "export/2 affiliate", %{conn: conn} do
      affiliate = Factories.insert!(:affiliate)

      %{user: user1} =
        Factories.insert!(:affiliate_user, %{affiliate: affiliate, identifier: "affiliate_id_1"})

      %{user: user2} =
        Factories.insert!(:affiliate_user, %{affiliate: affiliate, identifier: "affiliate_id_2"})

      %{user: user3} =
        Factories.insert!(:affiliate_user, %{affiliate: affiliate, identifier: "affiliate_id_3"})

      crew_auth_node =
        Factories.build(:auth_node, %{
          role_assignments: [
            Factories.build(:participant, %{user: user1}),
            Factories.build(:participant, %{user: user2}),
            Factories.build(:participant, %{user: user3})
          ]
        })

      crew = Factories.insert!(:crew, %{auth_node: crew_auth_node})

      consent_agreement =
        Factories.insert!(:consent_agreement, %{
          revisions: [
            %{
              source: "Consent agreement v1",
              signatures: [
                %{user: user2}
              ]
            }
          ]
        })

      assignment =
        %{workflow: workflow} =
        Factories.insert!(:assignment, %{
          crew: crew,
          special: :data_donation,
          status: :online,
          consent_agreement: consent_agreement,
          affiliate: affiliate
        })

      [%{id: item_1_id}, %{id: item_2_id}] =
        ["Task 1", "Task 2"]
        |> Enum.map(&Factories.insert!(:workflow_item, %{workflow: workflow, title: &1}))

      member_1 = Factories.insert!(:crew_member, %{crew: crew, user: user1})
      member_2 = Factories.insert!(:crew_member, %{crew: crew, user: user2})
      _member_3 = Factories.insert!(:crew_member, %{crew: crew, user: user3})

      Factories.insert!(:crew_task, %{
        identifier: ["item=#{item_1_id}", "member=#{member_1.id}"],
        crew: crew,
        auth_node: %Mica.Authorization.Node{},
        started_at: ~N[2024-09-30 19:36:39],
        completed_at: ~N[2024-09-30 19:36:39],
        status: :rejected
      })

      Factories.insert!(:crew_task, %{
        identifier: ["item=#{item_2_id}", "member=#{member_1.id}"],
        crew: crew,
        auth_node: %Mica.Authorization.Node{},
        started_at: ~N[2024-09-30 19:36:39],
        status: :pending
      })

      Factories.insert!(:crew_task, %{
        identifier: ["item=#{item_1_id}", "member=#{member_2.id}"],
        crew: crew,
        auth_node: %Mica.Authorization.Node{},
        started_at: ~N[2024-09-30 19:36:39],
        completed_at: ~N[2024-09-30 19:36:39],
        status: :accepted
      })

      Factories.insert!(:crew_task, %{
        identifier: ["item=#{item_2_id}", "member=#{member_2.id}"],
        crew: crew,
        auth_node: %Mica.Authorization.Node{},
        started_at: ~N[2024-09-30 19:36:39],
        completed_at: ~N[2024-09-30 19:36:39],
        status: :completed
      })

      Monitor.Factories.create_monitor_event_consent_declined(assignment, user3.id)

      response =
        conn
        |> assign_owner(assignment)
        |> Assignment.Controller.export_progress(%{"id" => "#{assignment.id}"})

      assert response.resp_body =~ "Participant,Consent,Task 1,Task 2\r\n"
      assert response.resp_body =~ "affiliate_id_1,no,rejected,started\r\n"
      assert response.resp_body =~ "affiliate_id_2,yes,accepted,finished\r\n"
      assert response.resp_body =~ "affiliate_id_3,no,n/a,n/a\r\n"
    end

    test "export/2 external panel", %{conn: conn} do
      %{user: user1} =
        Factories.insert!(:external_user, %{organisation: "org", external_id: "external_id_1"})

      %{user: user2} =
        Factories.insert!(:external_user, %{organisation: "org", external_id: "external_id_2"})

      %{user: user3} =
        Factories.insert!(:external_user, %{organisation: "org", external_id: "external_id_3"})

      crew_auth_node =
        Factories.build(:auth_node, %{
          role_assignments: [
            Factories.build(:participant, %{user: user1}),
            Factories.build(:participant, %{user: user2}),
            Factories.build(:participant, %{user: user3})
          ]
        })

      crew = Factories.insert!(:crew, %{auth_node: crew_auth_node})

      consent_agreement =
        Factories.insert!(:consent_agreement, %{
          revisions: [
            %{
              source: "Consent agreement v1",
              signatures: [
                %{user: user2}
              ]
            }
          ]
        })

      assignment =
        %{workflow: workflow} =
        Factories.insert!(:assignment, %{
          crew: crew,
          special: :data_donation,
          status: :online,
          consent_agreement: consent_agreement,
          external_panel: :liss
        })

      [%{id: item_1_id}, %{id: item_2_id}] =
        ["Task 1", "Task 2"]
        |> Enum.map(&Factories.insert!(:workflow_item, %{workflow: workflow, title: &1}))

      member_1 = Factories.insert!(:crew_member, %{crew: crew, user: user1})
      member_2 = Factories.insert!(:crew_member, %{crew: crew, user: user2})
      _member_3 = Factories.insert!(:crew_member, %{crew: crew, user: user3})

      Factories.insert!(:crew_task, %{
        identifier: ["item=#{item_1_id}", "member=#{member_1.id}"],
        crew: crew,
        auth_node: %Mica.Authorization.Node{},
        started_at: ~N[2024-09-30 19:36:39],
        completed_at: ~N[2024-09-30 19:36:39],
        status: :rejected
      })

      Factories.insert!(:crew_task, %{
        identifier: ["item=#{item_2_id}", "member=#{member_1.id}"],
        crew: crew,
        auth_node: %Mica.Authorization.Node{},
        started_at: ~N[2024-09-30 19:36:39],
        status: :pending
      })

      Factories.insert!(:crew_task, %{
        identifier: ["item=#{item_1_id}", "member=#{member_2.id}"],
        crew: crew,
        auth_node: %Mica.Authorization.Node{},
        started_at: ~N[2024-09-30 19:36:39],
        completed_at: ~N[2024-09-30 19:36:39],
        status: :accepted
      })

      Factories.insert!(:crew_task, %{
        identifier: ["item=#{item_2_id}", "member=#{member_2.id}"],
        crew: crew,
        auth_node: %Mica.Authorization.Node{},
        started_at: ~N[2024-09-30 19:36:39],
        completed_at: ~N[2024-09-30 19:36:39],
        status: :completed
      })

      Monitor.Factories.create_monitor_event_consent_declined(assignment, user3.id)

      response =
        conn
        |> assign_owner(assignment)
        |> Assignment.Controller.export_progress(%{"id" => "#{assignment.id}"})

      assert response.resp_body =~ "Participant,Consent,Task 1,Task 2\r\n"
      assert response.resp_body =~ "external_id_1,no,rejected,started\r\n"
      assert response.resp_body =~ "external_id_2,yes,accepted,finished\r\n"
      assert response.resp_body =~ "external_id_3,no,n/a,n/a\r\n"
    end
  end

  describe "export study setup" do
    setup :login_as_member

    test "streams a zip holding next-metadata.json and an ro-crate description", %{conn: conn} do
      assignment = Assignment.Factories.create_assignment(31, 10, :online)
      :ok = Mica.Authorization.assign_role(conn.assigns.current_user, assignment, :owner)

      conn = get(conn, ~m"/assignment/#{assignment.id}/export")

      assert conn.status == 200
      assert [content_type] = get_resp_header(conn, "content-type")
      assert content_type =~ "application/zip"
      assert [disposition] = get_resp_header(conn, "content-disposition")
      assert URI.decode(disposition) =~ ~r/assignment_#{assignment.id}_\d+\.zip/

      {:ok, files} = :zip.unzip(conn.resp_body, [:memory])
      contents = Map.new(files, fn {path, data} -> {to_string(path), data} end)

      assert [metadata_path] = Enum.filter(Map.keys(contents), &(&1 =~ ~r|/next-metadata\.json$|))
      assert %{"format_version" => 1} = Jason.decode!(contents[metadata_path])

      assert [crate_path] =
               Enum.filter(Map.keys(contents), &(&1 =~ ~r|/ro-crate-metadata\.json$|))

      crate = Jason.decode!(contents[crate_path])
      root = Enum.find(crate["@graph"], &(&1["@id"] == "./"))
      parts = Enum.map(root["hasPart"], & &1["@id"])
      folder = Path.dirname(crate_path)

      assert folder == "assignment_#{assignment.id}"
      assert crate["@context"] == "https://w3id.org/ro/crate/1.1/context"
      assert "next-metadata.json" in parts
      assert Enum.all?(parts, &Map.has_key?(contents, "#{folder}/#{&1}"))

      # a clean export carries no warnings document, in the zip nor in the crate
      assert Enum.filter(Map.keys(contents), &(&1 =~ ~r|/export-warnings\.json$|)) == []
      refute "export-warnings.json" in parts
    end

    test "denies a member who does not own the assignment", %{conn: conn} do
      %{id: id} = Assignment.Factories.create_assignment(31, 10, :online)

      conn = get(conn, ~m"/assignment/#{id}/export")

      assert conn.status == 403
    end
  end

  describe "export progress authorization" do
    setup :login_as_member

    test "denies a member who does not own the assignment", %{conn: conn} do
      %{id: id} = Assignment.Factories.create_assignment(31, 10, :online)

      conn = get(conn, ~m"/assignment/#{id}/export-progress")

      assert conn.status == 403
    end
  end

  defp assign_owner(%{assigns: %{current_user: user}} = conn, assignment) do
    :ok = Mica.Authorization.assign_role(user, assignment, :owner)
    Plug.Conn.assign(conn, :branch, nil)
  end

  defp online_paid_assignment_id(subject_reward) do
    currency = Fund.Factories.create_currency("eur_apply_#{subject_reward}", :legal, "€", 2)
    fund = Fund.Factories.create_fund("apply_fund_#{subject_reward}", currency)

    info =
      Factories.insert!(:assignment_info, %{
        subject_count: 10,
        subject_reward: subject_reward,
        duration: "31",
        language: :en,
        devices: [:desktop]
      })

    %{id: id} = Factories.insert!(:assignment, %{info: info, fund: fund, status: :online})
    id
  end

  defp participant_entry(path),
    do: "/user/auth/identify/participant?return_to=#{URI.encode_www_form(path)}"

  defp assert_participant_task_unavailable(conn) do
    response = html_response(conn, 200)
    assert response =~ "error-participant_task_unavailable"
    assert response =~ "This task is no longer available to you"
    refute response =~ "removed from the study"
  end
end
