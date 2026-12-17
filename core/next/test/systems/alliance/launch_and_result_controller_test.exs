defmodule Next.Systems.Alliance.LaunchAndResultControllerTest do
  # Not async: the tests change the app's signing keys.
  use NextWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Mica.Factories
  alias Mica.Repo
  alias Systems.Account
  alias Systems.Account.Auth.Centerdata
  alias Systems.Account.Auth.SigningKey
  alias Systems.Alliance
  alias Systems.Assignment
  alias Systems.Crew

  @host "https://quest.example.org"
  @sub "12345"

  setup ctx do
    configured = Mica.Env.get(SigningKey)
    on_exit(fn -> Mica.Env.put(SigningKey, configured) end)
    Mica.Env.put(SigningKey, keys: [SigningKey.generate().private_key_pem])

    host_key = SigningKey.generate()
    org = Factories.insert!(:org_node, %{identifier: ["alliance", "quest"]})

    alliance =
      %Alliance.Model{org: org}
      |> Alliance.Model.changeset(%{
        name: "Quest",
        identity_provider: "centerdata",
        launch_url: "#{@host}/launch",
        audience: @host,
        issuer: @host,
        result_jwks: %{"keys" => [host_key.public_jwk]}
      })
      |> Repo.insert!()

    assignment = Assignment.Factories.create_questionnaire_assignment()
    [%{tool_ref: %{alliance_tool: tool}} = item] = assignment.workflow.items

    tool =
      tool
      |> Ecto.Changeset.change(alliance_id: alliance.id, questionnaire_id: "sel1")
      |> Repo.update!()

    user = Factories.insert!(:member)
    Assignment.Factories.add_participant(assignment, user)
    member = assignment.crew |> Crew.Public.get_member(user) |> Repo.preload(:user)
    identifier = Assignment.Private.task_identifier(assignment, item, member)
    task = Crew.Factories.create_task(assignment.crew, member, identifier)
    Repo.insert!(%Centerdata.UserModel{user: user, sub: @sub, email: user.email})

    {:ok, conn: conn, user: _user} = login(user, ctx)
    conn = signed_in_through_centerdata(conn, user)

    {:ok,
     conn: conn, user: user, host_key: host_key, assignment: assignment, tool: tool, task: task}
  end

  # A session that Centerdata's sign-in started, as `UserAuth.log_in_user/4` stores it
  defp signed_in_through_centerdata(conn, user) do
    token = Account.Public.generate_user_session_token(user, :browser, "centerdata")
    Plug.Conn.put_session(conn, :user_token, token)
  end

  defp launch_claims(conn, %{id: tool_id}) do
    conn = get(conn, "/alliance/launch/#{tool_id}")
    "#{@host}/launch?" <> query = redirected_to(conn)
    %{"launch_token" => token} = URI.decode_query(query)
    {:ok, %{claims: claims}} = Assent.JWTAdapter.AssentJWT.verify(token, nil, json_library: Jason)
    claims
  end

  defp result_token(
         %SigningKey{kid: kid, private_key_pem: pem},
         launch_claims,
         status,
         extra \\ %{}
       ) do
    %{"jti" => launch, "sub" => sub, "questionnaire_id" => questionnaire_id} = launch_claims
    now = System.os_time(:second)
    header = %{"alg" => "ES256", "kid" => kid, "typ" => "questionnaire-result+jwt"}

    claims = %{
      "iss" => @host,
      "aud" => NextWeb.Endpoint.url(),
      "sub" => sub,
      "questionnaire_id" => questionnaire_id,
      "launch" => launch,
      "status" => status,
      "jti" => Base.url_encode64(:crypto.strong_rand_bytes(12), padding: false),
      "iat" => now,
      "exp" => now + 300
    }

    claims = Map.merge(claims, extra)

    input = b64(Jason.encode!(header)) <> "." <> b64(Jason.encode!(claims))
    [entry] = :public_key.pem_decode(pem)

    {:"ECDSA-Sig-Value", r, s} =
      input
      |> :public_key.sign(:sha256, :public_key.pem_entry_decode(entry))
      |> then(&:public_key.der_decode(:"ECDSA-Sig-Value", &1))

    input <> "." <> b64(<<r::unsigned-big-256, s::unsigned-big-256>>)
  end

  defp b64(binary), do: Base.url_encode64(binary, padding: false)

  defp task(%Crew.TaskModel{id: id}), do: Repo.get!(Crew.TaskModel, id)

  describe "GET /alliance/launch/:tool_id" do
    test "doesn't launch a signed-in member who isn't a participant", %{
      tool: %{id: tool_id},
      task: task
    } do
      other = Factories.insert!(:member)
      Repo.insert!(%Centerdata.UserModel{user: other, sub: "other-sub", email: other.email})
      {:ok, conn: conn, user: _other} = login(other, %{conn: NextWeb.ConnCase.build_conn()})
      conn = signed_in_through_centerdata(conn, other)

      assert conn |> get("/alliance/launch/#{tool_id}") |> html_response(200) =~
               "no longer available"

      assert Repo.all(Alliance.LaunchModel) == []
      assert task(task).started_at == nil
    end

    test "doesn't launch a participant who hasn't signed the assignment's consent", %{
      conn: conn,
      tool: %{id: tool_id},
      task: task,
      assignment: assignment,
      user: user
    } do
      Assignment.Factories.switch_consent(assignment, :on)
      join_after_consent_switched_on(assignment, user)

      assert conn |> get("/alliance/launch/#{tool_id}") |> html_response(200) =~
               "no longer available"

      assert Repo.all(Alliance.LaunchModel) == []
      assert task(task).started_at == nil
    end

    test "fails loudly, with a 503 and a log line, when Next has no signing key", %{
      conn: conn,
      tool: %{id: tool_id}
    } do
      Mica.Env.put(SigningKey, keys: [])

      log =
        ExUnit.CaptureLog.capture_log(fn ->
          assert_error_sent(503, fn -> get(conn, "/alliance/launch/#{tool_id}") end)
        end)

      assert log =~ "SIGNING_KEY is not set"
      assert Repo.all(Alliance.LaunchModel) == []
    end

    test "doesn't launch while the assignment is offline", %{
      conn: conn,
      tool: %{id: tool_id},
      task: task,
      assignment: assignment
    } do
      assignment |> Ecto.Changeset.change(status: :offline) |> Repo.update!()

      assert conn |> get("/alliance/launch/#{tool_id}") |> html_response(200) =~
               "no longer available"

      assert Repo.all(Alliance.LaunchModel) == []
      assert task(task).started_at == nil
    end

    test "redirects to the Alliance with a launch token for the participant", %{
      conn: conn,
      tool: tool
    } do
      assert %{"sub" => @sub, "aud" => @host, "questionnaire_id" => "sel1"} =
               launch_claims(conn, tool)
    end

    test "sends a session that Centerdata's sign-in didn't start to that sign-in first", %{
      conn: conn,
      tool: %{id: tool_id},
      user: user
    } do
      token = Account.Public.generate_user_session_token(user)

      conn =
        conn |> Plug.Conn.put_session(:user_token, token) |> get("/alliance/launch/#{tool_id}")

      assert redirected_to(conn) == "/auth/centerdata"
      assert get_session(conn, :user_return_to) == "/alliance/launch/#{tool_id}"
    end

    test "doesn't start the task before the participant signed in through Centerdata", %{
      conn: conn,
      tool: tool,
      task: task,
      user: user
    } do
      token = Account.Public.generate_user_session_token(user)
      conn |> Plug.Conn.put_session(:user_token, token) |> get("/alliance/launch/#{tool.id}")

      assert task(task).started_at == nil
    end

    test "starts the task", %{conn: conn, tool: tool, task: task} do
      launch_claims(conn, tool)

      refute task(task).started_at == nil
    end

    test "shows the task as unavailable to a user who didn't sign in with the Alliance", %{
      conn: conn,
      tool: tool
    } do
      Repo.delete_all(Centerdata.UserModel)

      assert conn |> get("/alliance/launch/#{tool.id}") |> html_response(200) =~
               "no longer available"
    end

    test "shows the task as unavailable once it ended", %{conn: conn, tool: tool, task: task} do
      {:ok, _} = Crew.Public.complete_task(task, :signed_result)

      assert conn |> get("/alliance/launch/#{tool.id}") |> html_response(200) =~
               "no longer available"
    end

    test "says the task isn't set up yet while it has no questionnaire ID, and starts nothing", %{
      conn: conn,
      tool: tool,
      task: task
    } do
      tool |> Ecto.Changeset.change(questionnaire_id: nil) |> Repo.update!()

      assert conn |> get("/alliance/launch/#{tool.id}") |> html_response(200) =~
               "set up yet"

      assert task(task).started_at == nil
      assert Repo.all(Alliance.LaunchModel) == []
    end

    test "says so before sending a session to Centerdata's sign-in", %{
      conn: conn,
      tool: tool,
      user: user
    } do
      tool |> Ecto.Changeset.change(questionnaire_id: nil) |> Repo.update!()
      token = Account.Public.generate_user_session_token(user)

      conn =
        conn |> Plug.Conn.put_session(:user_token, token) |> get("/alliance/launch/#{tool.id}")

      assert html_response(conn, 200) =~ "set up yet"
    end
  end

  describe "GET /alliance/return" do
    test "records the result and redirects to the assignment", %{
      conn: conn,
      tool: tool,
      task: task,
      host_key: host_key,
      assignment: %{id: assignment_id}
    } do
      token = result_token(host_key, launch_claims(conn, tool), "completed")
      conn = get(conn, "/alliance/return", %{"result" => token})

      assert redirected_to(conn) == "/assignment/#{assignment_id}"
      assert task(task).status == :completed
    end

    test "refuses a token that doesn't check out, without it in the address bar", %{
      conn: conn,
      task: task
    } do
      conn = get(conn, "/alliance/return", %{"result" => "not.a.token"})

      assert redirected_to(conn) == "/alliance/return"
      assert conn |> recycle() |> get("/alliance/return") |> Map.get(:status) == 400
      assert task(task).status == :pending
    end

    test "records the result and goes to the start page when the crew has no assignment", %{
      conn: conn,
      tool: tool,
      task: task,
      host_key: host_key,
      assignment: assignment
    } do
      token = result_token(host_key, launch_claims(conn, tool), "completed")
      assignment |> Ecto.Changeset.change(crew_id: Factories.insert!(:crew).id) |> Repo.update!()

      conn = get(conn, "/alliance/return", %{"result" => token})

      assert redirected_to(conn) == Account.Public.start_page_path(conn.assigns.current_user)
      assert task(task).status == :completed
    end

    test "refuses a return without a result", %{conn: conn} do
      assert conn |> get("/alliance/return") |> Map.get(:status) == 400
    end
  end

  describe "POST /api/alliance/results" do
    test "answers 400, not 500, to a jti too long to store", %{
      conn: conn,
      tool: tool,
      task: task,
      host_key: host_key
    } do
      claims = launch_claims(conn, tool)

      token =
        result_token(host_key, claims, "completed", %{"jti" => String.duplicate("j", 3_200)})

      conn =
        NextWeb.ConnCase.build_conn()
        |> put_req_header("content-type", "application/jwt")
        |> post("/api/alliance/results", token)

      assert conn.status == 400
      assert task(task).status == :pending
    end

    test "records a result posted as application/jwt and answers 204", %{
      conn: conn,
      tool: tool,
      task: task,
      host_key: host_key
    } do
      token = result_token(host_key, launch_claims(conn, tool), "unavailable")

      conn =
        NextWeb.ConnCase.build_conn()
        |> put_req_header("content-type", "application/jwt")
        |> post("/api/alliance/results", token)

      assert conn.status == 204
      assert task(task).status == :unavailable
    end

    test "accepts a host that asks for application/jwt back", %{
      conn: conn,
      tool: tool,
      host_key: host_key
    } do
      token = result_token(host_key, launch_claims(conn, tool), "completed")

      conn =
        NextWeb.ConnCase.build_conn()
        |> put_req_header("content-type", "application/jwt")
        |> put_req_header("accept", "application/jwt")
        |> post("/api/alliance/results", token)

      assert conn.status == 204
    end

    test "answers 204 again for a result it already has", %{
      conn: conn,
      tool: tool,
      host_key: host_key
    } do
      claims = launch_claims(conn, tool)

      post_result = fn ->
        NextWeb.ConnCase.build_conn()
        |> put_req_header("content-type", "application/jwt")
        |> post("/api/alliance/results", result_token(host_key, claims, "completed"))
      end

      assert post_result.().status == 204
      assert post_result.().status == 204
    end

    test "answers 400 to a token that doesn't check out", %{task: task} do
      conn =
        NextWeb.ConnCase.build_conn()
        |> put_req_header("content-type", "application/jwt")
        |> post("/api/alliance/results", "not.a.token")

      assert conn.status == 400
      assert task(task).status == :pending
    end
  end

  # As if the member joined once consent was on, so they still have to sign it
  defp join_after_consent_switched_on(%{crew: crew}, user) do
    joined_at =
      NaiveDateTime.utc_now() |> NaiveDateTime.add(60) |> NaiveDateTime.truncate(:second)

    crew
    |> Crew.Public.get_member(user)
    |> Ecto.Changeset.change(inserted_at: joined_at)
    |> Repo.update!()
  end

  describe "GET /assignment/callback/:workflow_item_id" do
    # The plain questionnaire link's other return route
    test "leaves a task at an Alliance open, without a result", %{
      conn: conn,
      task: task,
      assignment: %{workflow: %{items: [item]}}
    } do
      get(conn, "/assignment/callback/#{item.id}")

      assert task(task).status == :pending
      assert Repo.all(Alliance.ResultModel) == []
    end
  end

  describe "the single task view's complete_task event" do
    # The view the crew page shows for an assignment with one task, pushed the event a
    # client can send
    test "leaves a task at an Alliance open, without a result", %{
      conn: conn,
      user: user,
      task: task,
      assignment: %{id: assignment_id}
    } do
      context =
        Frameworks.Concept.LiveContext.new(%{
          assignment_id: assignment_id,
          current_user: user,
          panel_info: nil
        })

      {:ok, view, _html} =
        live_isolated(
          Map.put(conn, :request_path, "/assignment/#{assignment_id}"),
          Assignment.CrewTaskSingleView,
          session: %{"live_context" => context}
        )

      render_hook(view, "complete_task", %{})

      assert task(task).status == :pending
      assert Repo.all(Alliance.ResultModel) == []
    end
  end

  describe "GET /alliance/:id/callback" do
    # The plain questionnaire link's return page (mono#2139) completes the visitor's task;
    # for a task at an Alliance, only a signed result does
    test "leaves a task at an Alliance open, without a result", %{
      conn: conn,
      tool: tool,
      task: task,
      assignment: %{id: assignment_id}
    } do
      assert {:error, {:live_redirect, %{to: to}}} = live(conn, "/alliance/#{tool.id}/callback")
      assert to == "/assignment/#{assignment_id}"
      assert task(task).status == :pending
      assert Repo.all(Alliance.ResultModel) == []
    end
  end
end
