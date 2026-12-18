defmodule Systems.Alliance.LaunchAndResultTest do
  use Mica.DataCase, async: false

  import Mock

  alias Assent.JWTAdapter.AssentJWT
  alias Mica.Factories
  alias Mica.Repo
  alias Systems.Account
  alias Systems.Account.Auth.Centerdata
  alias Systems.Account.Auth.SigningKey
  alias Systems.Alliance
  alias Systems.Assignment
  alias Systems.Crew
  alias Systems.Fund

  @issuer "https://next.example.org"
  @return_url "https://next.example.org/alliance/return"
  @context %{issuer: @issuer, return_url: @return_url}
  @host "https://quest.example.org"
  @sub "12345"
  @questionnaire_id "sel0M6v8HyyK6432AoF5"

  setup do
    configured = Mica.Env.get(SigningKey)
    account = Application.get_env(:mica, :account)

    on_exit(fn ->
      Mica.Env.put(SigningKey, configured)

      if account,
        do: Application.put_env(:mica, :account, account),
        else: Application.delete_env(:mica, :account)
    end)

    Application.put_env(:mica, :account,
      auth_methods: %{centerdata: %{satellite: true, provider: %{expose_sub: true}}}
    )

    next_key = SigningKey.generate()
    Mica.Env.put(SigningKey, keys: [next_key.private_key_pem])

    host_key = SigningKey.generate()
    alliance = insert_alliance(host_key)

    assignment = Assignment.Factories.create_questionnaire_assignment()
    [%{tool_ref: %{alliance_tool: tool}} = item] = assignment.workflow.items

    tool =
      tool
      |> Ecto.Changeset.change(alliance_id: alliance.id, questionnaire_id: @questionnaire_id)
      |> Repo.update!()
      |> Repo.preload(:alliance, force: true)

    user = Factories.insert!(:member)
    Assignment.Factories.add_participant(assignment, user)
    member = assignment.crew |> Crew.Public.get_member(user) |> Repo.preload(:user)
    identifier = Assignment.Private.task_identifier(assignment, item, member)
    task = Crew.Factories.create_task(assignment.crew, member, identifier)
    sign_in_with_centerdata(user, @sub)

    {:ok,
     next_key: next_key,
     host_key: host_key,
     alliance: alliance,
     assignment: assignment,
     tool: tool,
     task: task,
     user: user}
  end

  defp insert_alliance(%SigningKey{public_jwk: public_jwk}, attrs \\ %{}) do
    org =
      Factories.insert!(:org_node, %{
        identifier: ["alliance", "#{System.unique_integer([:positive])}"]
      })

    %Alliance.Model{org: org}
    |> Alliance.Model.changeset(
      Map.merge(
        %{
          name: "Quest",
          identity_provider: "centerdata",
          launch_url: "#{@host}/launch?panel=liss",
          audience: @host,
          issuer: @host,
          result_jwks: %{"keys" => [public_jwk]}
        },
        attrs
      )
    )
    |> Repo.insert!()
  end

  defp sign_in_with_centerdata(user, sub) do
    Repo.insert!(%Centerdata.UserModel{user: user, sub: sub, email: user.email})
  end

  defp launch!(%{tool: tool, task: task, user: user}) do
    {:ok, url} = Alliance.Public.launch(tool, task, user, @context)
    %{"launch_token" => token} = url |> URI.parse() |> Map.get(:query) |> URI.decode_query()
    {:ok, %{claims: claims}} = AssentJWT.verify(token, nil, json_library: Jason)
    claims
  end

  # A result token as the Alliance signs it, with `claims` and `header` on top of the defaults
  defp result_token(%SigningKey{} = key, launch_claims, claims \\ %{}, header \\ %{}) do
    %{"jti" => launch, "sub" => sub, "questionnaire_id" => questionnaire_id} = launch_claims
    now = System.os_time(:second)

    defaults = %{
      "iss" => @host,
      "aud" => @issuer,
      "sub" => sub,
      "questionnaire_id" => questionnaire_id,
      "launch" => launch,
      "status" => "completed",
      "jti" => Base.url_encode64(:crypto.strong_rand_bytes(12), padding: false),
      "iat" => now,
      "exp" => now + 300
    }

    jws(key, Map.merge(defaults, claims), header)
  end

  defp jws(%SigningKey{kid: kid, private_key_pem: pem}, claims, header) do
    # A header field set to nil is left out
    header =
      %{"alg" => "ES256", "kid" => kid, "typ" => "questionnaire-result+jwt"}
      |> Map.merge(header)
      |> Map.reject(fn {_name, value} -> is_nil(value) end)

    input = b64(Jason.encode!(header)) <> "." <> b64(Jason.encode!(claims))
    [entry] = :public_key.pem_decode(pem)

    {:"ECDSA-Sig-Value", r, s} =
      input
      |> :public_key.sign(:sha256, :public_key.pem_entry_decode(entry))
      |> then(&:public_key.der_decode(:"ECDSA-Sig-Value", &1))

    input <> "." <> b64(<<r::unsigned-big-256, s::unsigned-big-256>>)
  end

  defp b64(binary), do: Base.url_encode64(binary, padding: false)

  defp task_status(%Crew.TaskModel{id: id}), do: Repo.get!(Crew.TaskModel, id).status

  # As a verified `completed` result ends it
  defp end_task(task) do
    {:ok, %{crew_task: task}} = Crew.Public.complete_task(task, :signed_result)
    task
  end

  describe "completing a task at an Alliance without a result" do
    test "Crew.Public.complete_task/1 refuses it", ctx do
      assert {:error, :signed_result_required} = Crew.Public.complete_task(ctx.task)
      assert task_status(ctx.task) == :pending
    end

    test "Crew.Public.complete_task!/1 leaves it pending", ctx do
      assert Crew.Public.complete_task!(ctx.task) == nil
      assert task_status(ctx.task) == :pending
    end

    test "Assignment.Public.complete_task/2 leaves it pending", ctx do
      Assignment.Public.complete_task(ctx.tool, ctx.user)

      assert task_status(ctx.task) == :pending
    end

    test "is refused only for a task at an Alliance: a questionnaire link's task completes",
         ctx do
      ctx.tool |> Ecto.Changeset.change(alliance_id: nil) |> Repo.update!()

      assert {:ok, %{crew_task: %{status: :completed}}} = Crew.Public.complete_task(ctx.task)
    end
  end

  describe "launch/4" do
    test "redirects to the Alliance's launch URL, keeping its query", ctx do
      {:ok, url} = Alliance.Public.launch(ctx.tool, ctx.task, ctx.user, @context)

      assert %URI{scheme: "https", host: "quest.example.org", path: "/launch", query: query} =
               URI.parse(url)

      assert %{"panel" => "liss", "launch_token" => _token} = URI.decode_query(query)
    end

    test "signs a launch token that checks out against Next's published keys", ctx do
      {:ok, url} = Alliance.Public.launch(ctx.tool, ctx.task, ctx.user, @context)
      %{"launch_token" => token} = url |> URI.parse() |> Map.get(:query) |> URI.decode_query()
      %{"keys" => [jwk]} = SigningKey.key_set()

      assert {:ok, %{verified?: true, header: header}} =
               AssentJWT.verify(token, jwk, json_library: Jason)

      assert %{"alg" => "ES256", "typ" => "questionnaire-launch+jwt", "kid" => kid} = header
      assert kid == ctx.next_key.kid
    end

    test "names the participant by the sub of the Alliance's own sign-in", ctx do
      assert %{
               "iss" => @issuer,
               "aud" => @host,
               "sub" => @sub,
               "questionnaire_id" => @questionnaire_id,
               "return_url" => @return_url
             } = launch!(ctx)
    end

    test "expires the launch token after 60 seconds", ctx do
      %{"iat" => iat, "exp" => exp} = launch!(ctx)

      assert exp - iat == 60
    end

    test "records the launch under its jti", ctx do
      %{"jti" => jti} = launch!(ctx)
      task_id = ctx.task.id
      alliance_id = ctx.alliance.id

      assert %Alliance.LaunchModel{task_id: ^task_id, alliance_id: ^alliance_id} =
               Repo.get_by(Alliance.LaunchModel, jti: jti)
    end

    test "keeps no copy of the sub: it stays in the satellite of the Alliance's sign-in", ctx do
      launch!(ctx)

      assert ["centerdata_user"] == Mica.StoredValues.tables_holding(@sub)
    end

    test "gives every launch its own jti", ctx do
      %{"jti" => first} = launch!(ctx)
      %{"jti" => second} = launch!(ctx)

      refute first == second
    end

    test "refuses a user who didn't sign in with the Alliance's sign-in", ctx do
      other = Factories.insert!(:member)

      assert {:error, :not_signed_in_with_identity_provider} =
               Alliance.Public.launch(ctx.tool, ctx.task, other, @context)
    end

    test "refuses a completed task", ctx do
      task = end_task(ctx.task)

      assert {:error, :task_ended} = Alliance.Public.launch(ctx.tool, task, ctx.user, @context)
    end

    test "refuses an unavailable task", ctx do
      {:ok, %{crew_task: task}} = Crew.Public.make_task_unavailable(ctx.task)

      assert {:error, :task_ended} = Alliance.Public.launch(ctx.tool, task, ctx.user, @context)
    end

    test "refuses a task without a questionnaire ID as not set up, and records nothing", ctx do
      for blank <- [nil, "", "   "] do
        tool = %{ctx.tool | questionnaire_id: blank}

        assert {:error, :not_configured} =
                 Alliance.Public.launch(tool, ctx.task, ctx.user, @context),
               inspect(blank)
      end

      assert Repo.aggregate(Alliance.LaunchModel, :count) == 0
      assert Repo.reload!(ctx.task).started_at == nil
    end

    test "marks the task started", ctx do
      launch!(ctx)

      assert %Crew.TaskModel{started_at: %NaiveDateTime{}} = Repo.reload!(ctx.task)
    end

    test "refuses a task that a result ended after it was read, and leaves it as it ended",
         ctx do
      ended = end_task(ctx.task)

      assert {:error, :task_ended} =
               Alliance.Public.launch(ctx.tool, ctx.task, ctx.user, @context)

      assert Repo.reload!(ctx.task).started_at == ended.started_at
      assert Repo.aggregate(Alliance.LaunchModel, :count) == 0
    end

    test "returns no_signing_key when Next has no key", ctx do
      Mica.Env.put(SigningKey, keys: [])

      assert {:error, :no_signing_key} =
               Alliance.Public.launch(ctx.tool, ctx.task, ctx.user, @context)
    end

    test "keeps no launch when it couldn't sign it", ctx do
      Mica.Env.put(SigningKey, keys: [])
      {:error, :no_signing_key} = Alliance.Public.launch(ctx.tool, ctx.task, ctx.user, @context)

      assert Repo.aggregate(Alliance.LaunchModel, :count) == 0
    end

    test "appends the token to the registered query as it is", ctx do
      ctx.alliance
      |> Ecto.Changeset.change(launch_url: "#{@host}/launch?b=2&a=x%20y")
      |> Repo.update!()

      tool = Repo.preload(ctx.tool, :alliance, force: true)
      {:ok, url} = Alliance.Public.launch(tool, ctx.task, ctx.user, @context)

      assert String.starts_with?(url, "#{@host}/launch?b=2&a=x%20y&launch_token=")
    end
  end

  describe "record_result/2" do
    test "completed completes the task", ctx do
      token = result_token(ctx.host_key, launch!(ctx))

      assert {:ok, %{status: :completed}} = Alliance.Public.record_result(token, @issuer)
      assert task_status(ctx.task) == :completed
    end

    test "completed for a member who already finished at the Alliance completes the task", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{"reason" => "already_finished"})

      assert {:ok, %{status: :completed}} = Alliance.Public.record_result(token, @issuer)
      assert task_status(ctx.task) == :completed
    end

    test "unavailable ends the task without completing it", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{"status" => "unavailable"})

      assert {:ok, %{status: :unavailable}} = Alliance.Public.record_result(token, @issuer)
      assert task_status(ctx.task) == :unavailable
    end

    test "a participant whose task ended unavailable has the status completed", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{"status" => "unavailable"})
      {:ok, _} = Alliance.Public.record_result(token, @issuer)

      assert Assignment.Public.status(ctx.assignment, ctx.user) == :completed
    end

    test "incomplete leaves the task open", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{"status" => "incomplete"})

      assert {:ok, %{status: :incomplete}} = Alliance.Public.record_result(token, @issuer)
      assert task_status(ctx.task) == :pending
    end

    test "keeps the platform's reason", ctx do
      %{"jti" => launch} = claims = launch!(ctx)

      token =
        result_token(ctx.host_key, claims, %{"status" => "unavailable", "reason" => "screenout"})

      {:ok, _result} = Alliance.Public.record_result(token, @issuer)

      assert %Alliance.ResultModel{reason: "screenout"} =
               Repo.one(
                 from(r in Alliance.ResultModel,
                   join: l in assoc(r, :launch),
                   where: l.jti == ^launch
                 )
               )
    end

    test "records the same result by return and by webhook once", ctx do
      claims = launch!(ctx)

      {:ok, _} = Alliance.Public.record_result(result_token(ctx.host_key, claims), @issuer)
      {:ok, _} = Alliance.Public.record_result(result_token(ctx.host_key, claims), @issuer)

      assert Repo.aggregate(Alliance.ResultModel, :count) == 1
    end

    test "acknowledges a replayed token of a result it already has", ctx do
      token = result_token(ctx.host_key, launch!(ctx))
      {:ok, _} = Alliance.Public.record_result(token, @issuer)

      assert {:ok, %{status: :completed}} = Alliance.Public.record_result(token, @issuer)
    end

    test "refuses a token whose jti another result used", ctx do
      claims = launch!(ctx)

      {:ok, _} =
        Alliance.Public.record_result(
          result_token(ctx.host_key, claims, %{"jti" => "same"}),
          @issuer
        )

      token = result_token(ctx.host_key, claims, %{"jti" => "same", "status" => "unavailable"})

      assert {:error, :replayed} = Alliance.Public.record_result(token, @issuer)
      assert task_status(ctx.task) == :completed
    end

    test "a later result doesn't reopen a completed task", ctx do
      claims = launch!(ctx)
      {:ok, _} = Alliance.Public.record_result(result_token(ctx.host_key, claims), @issuer)

      token = result_token(ctx.host_key, claims, %{"status" => "incomplete"})
      {:ok, _} = Alliance.Public.record_result(token, @issuer)

      assert task_status(ctx.task) == :completed
    end

    test "a later completed doesn't change an unavailable task", ctx do
      claims = launch!(ctx)
      unavailable = result_token(ctx.host_key, claims, %{"status" => "unavailable"})
      {:ok, _} = Alliance.Public.record_result(unavailable, @issuer)

      {:ok, _} = Alliance.Public.record_result(result_token(ctx.host_key, claims), @issuer)

      assert task_status(ctx.task) == :unavailable
    end

    test "applies a result it stored earlier but never applied to the task", ctx do
      %{"jti" => launch_jti} = claims = launch!(ctx)
      launch = Repo.get_by!(Alliance.LaunchModel, jti: launch_jti)

      Repo.insert!(%Alliance.ResultModel{
        launch: launch,
        alliance_id: launch.alliance_id,
        status: :completed,
        jti: "stored-earlier",
        expires_at: DateTime.add(DateTime.utc_now(:second), 300)
      })

      {:ok, _} = Alliance.Public.record_result(result_token(ctx.host_key, claims), @issuer)

      assert task_status(ctx.task) == :completed
    end

    test "keeps a reason longer than 255 characters", ctx do
      reason = String.duplicate("r", 300)

      token =
        result_token(ctx.host_key, launch!(ctx), %{"status" => "unavailable", "reason" => reason})

      assert {:ok, %{status: :unavailable}} = Alliance.Public.record_result(token, @issuer)
      assert %Alliance.ResultModel{reason: ^reason} = Repo.one(Alliance.ResultModel)
    end

    test "accepts a jti longer than 255 characters", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{"jti" => String.duplicate("j", 300)})

      assert {:ok, %{status: :completed}} = Alliance.Public.record_result(token, @issuer)
    end

    test "refuses a jti longer than 1024 bytes without raising", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{"jti" => String.duplicate("j", 3_200)})

      assert {:error, :malformed} = Alliance.Public.record_result(token, @issuer)
      assert task_status(ctx.task) == :pending
    end

    test "accepts aud as a list that holds Next's issuer", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{"aud" => [@issuer]})

      assert {:ok, %{status: :completed}} = Alliance.Public.record_result(token, @issuer)
    end

    test "refuses aud as a list without Next's issuer", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{"aud" => ["https://other.example"]})

      assert {:error, :audience} = Alliance.Public.record_result(token, @issuer)
    end

    test "refuses an exp past the year 9999 without raising", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{"exp" => 253_402_300_800})

      assert {:error, :malformed} = Alliance.Public.record_result(token, @issuer)
    end

    test "accepts exp as a number with a fraction", ctx do
      exp = System.os_time(:second) + 300.5
      token = result_token(ctx.host_key, launch!(ctx), %{"exp" => exp})

      assert {:ok, %{status: :completed}} = Alliance.Public.record_result(token, @issuer)
    end

    test "emits the Monitor's telemetry of the task's completion once it committed", ctx do
      test = self()
      handler = "alliance-monitor-#{System.unique_integer([:positive])}"

      :telemetry.attach(
        handler,
        [:monitor, :event, :count],
        fn _name, _value, meta, _ ->
          send(test, {:monitor, meta})
        end,
        nil
      )

      on_exit(fn -> :telemetry.detach(handler) end)

      {:ok, _} = Alliance.Public.record_result(result_token(ctx.host_key, launch!(ctx)), @issuer)

      assert_received {:monitor, %{"topic" => "finished", "workflow_item" => _}}
      assert_received {:monitor, %{"topic" => "finished", "assignment" => _}}
    end

    test "of two final results for two launches of one task, the first ends it", ctx do
      first = launch!(ctx)
      second = launch!(ctx)

      {:ok, _} = Alliance.Public.record_result(result_token(ctx.host_key, first), @issuer)

      {:ok, _} =
        Alliance.Public.record_result(
          result_token(ctx.host_key, second, %{"status" => "unavailable"}),
          @issuer
        )

      assert task_status(ctx.task) == :completed
    end

    test "refuses an expired token", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{"exp" => System.os_time(:second) - 31})

      assert {:error, :expired} = Alliance.Public.record_result(token, @issuer)
      assert task_status(ctx.task) == :pending
    end

    test "allows 30 seconds of clock skew", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{"exp" => System.os_time(:second) - 20})

      assert {:ok, _} = Alliance.Public.record_result(token, @issuer)
    end

    test "refuses a token signed with another key under the Alliance's kid", ctx do
      forger = %SigningKey{SigningKey.generate() | kid: ctx.host_key.kid}
      token = result_token(forger, launch!(ctx))

      assert {:error, :signature} = Alliance.Public.record_result(token, @issuer)
      assert task_status(ctx.task) == :pending
    end

    test "refuses a token with a kid the Alliance doesn't have", ctx do
      token = result_token(SigningKey.generate(), launch!(ctx))

      assert {:error, :unknown_key} = Alliance.Public.record_result(token, @issuer)
    end

    test "refuses a header without kid", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{}, %{"kid" => nil})

      assert {:error, :header} = Alliance.Public.record_result(token, @issuer)
    end

    test "refuses a result for another questionnaire than the launch's", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{"questionnaire_id" => "another"})

      assert {:error, :unknown_launch} = Alliance.Public.record_result(token, @issuer)
      assert task_status(ctx.task) == :pending
    end

    test "accepts a jti that another Alliance used", ctx do
      other =
        insert_alliance(SigningKey.generate(), %{
          audience: "https://other.example",
          issuer: "https://other.example"
        })

      other_launch =
        Repo.insert!(%Alliance.LaunchModel{
          jti: "other-launch",
          alliance: other,
          task: ctx.task,
          user: ctx.user,
          questionnaire_id: @questionnaire_id,
          expires_at: DateTime.add(DateTime.utc_now(:second), 60)
        })

      Repo.insert!(%Alliance.ResultModel{
        launch: other_launch,
        alliance: other,
        status: :incomplete,
        jti: "same",
        expires_at: DateTime.add(DateTime.utc_now(:second), 300)
      })

      token = result_token(ctx.host_key, launch!(ctx), %{"jti" => "same"})

      assert {:ok, %{status: :completed}} = Alliance.Public.record_result(token, @issuer)
    end

    test "refuses another typ", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{}, %{"typ" => "JWT"})

      assert {:error, :header} = Alliance.Public.record_result(token, @issuer)
    end

    test "refuses HS256", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{}, %{"alg" => "HS256"})

      assert {:error, :header} = Alliance.Public.record_result(token, @issuer)
    end

    test "refuses alg none", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{}, %{"alg" => "none"})

      assert {:error, :header} = Alliance.Public.record_result(token, @issuer)
    end

    test "refuses a token for another audience", ctx do
      token =
        result_token(ctx.host_key, launch!(ctx), %{"aud" => "https://elsewhere.example.org"})

      assert {:error, :audience} = Alliance.Public.record_result(token, @issuer)
    end

    test "refuses an issuer Next doesn't know", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{"iss" => "https://unknown.example.org"})

      assert {:error, :unknown_issuer} = Alliance.Public.record_result(token, @issuer)
    end

    test "refuses a result for a launch Next issued to another Alliance", ctx do
      other_key = SigningKey.generate()
      other = "https://other.example.org"
      insert_alliance(other_key, %{issuer: other, audience: other, launch_url: other})
      token = result_token(other_key, launch!(ctx), %{"iss" => other})

      assert {:error, :unknown_launch} = Alliance.Public.record_result(token, @issuer)
      assert task_status(ctx.task) == :pending
    end

    test "refuses a result for another sub than the launch's", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{"sub" => "99999"})

      assert {:error, :unknown_launch} = Alliance.Public.record_result(token, @issuer)
    end

    test "refuses a result once the member's satellite is gone: Next no longer knows their sub",
         ctx do
      token = result_token(ctx.host_key, launch!(ctx))
      {:ok, _} = Account.Auth.remove_auth_methods(ctx.user)

      assert {:error, :unknown_launch} = Alliance.Public.record_result(token, @issuer)
      assert task_status(ctx.task) == :pending
    end

    test "refuses a status the contract doesn't know", ctx do
      token = result_token(ctx.host_key, launch!(ctx), %{"status" => "screenout"})

      assert {:error, :status} = Alliance.Public.record_result(token, @issuer)
    end

    test "refuses text that isn't a token" do
      assert {:error, :malformed} = Alliance.Public.record_result("not.a.token", @issuer)
    end
  end

  describe "deleting the participant's satellite" do
    # As account deletion (d-0964) or a sign-in transfer to another provider does
    test "keeps their launches and results, and leaves their sub nowhere", ctx do
      {:ok, _} = Alliance.Public.record_result(result_token(ctx.host_key, launch!(ctx)), @issuer)

      {:ok, _} = Account.Auth.remove_auth_methods(ctx.user)

      assert [] == Mica.StoredValues.columns_holding(@sub)
      assert Repo.aggregate(Alliance.LaunchModel, :count) == 1
      assert Repo.aggregate(Alliance.ResultModel, :count) == 1
    end
  end

  describe "deleting the participant's account" do
    test "deletes their launches and results", ctx do
      {:ok, _} = Alliance.Public.record_result(result_token(ctx.host_key, launch!(ctx)), @issuer)

      # An opt-out deletes the user's row by hand (mono#2158); the features row, which has
      # no cascade, goes first
      Repo.delete_all(from(f in Account.FeaturesModel, where: f.user_id == ^ctx.user.id))
      Repo.delete!(ctx.user)

      assert Repo.aggregate(Alliance.LaunchModel, :count) == 0
      assert Repo.aggregate(Alliance.ResultModel, :count) == 0
    end
  end

  describe "deleting an Alliance or its organisation" do
    test "is refused while the Alliance has a task", ctx do
      assert_raise Ecto.ConstraintError, fn -> Repo.delete(ctx.alliance) end
      assert Repo.reload!(ctx.tool).alliance_id == ctx.alliance.id
    end

    test "is refused while the Alliance has launches, which keep their results", ctx do
      {:ok, _} = Alliance.Public.record_result(result_token(ctx.host_key, launch!(ctx)), @issuer)
      ctx.tool |> Ecto.Changeset.change(alliance_id: nil) |> Repo.update!()

      assert_raise Ecto.ConstraintError, fn -> Repo.delete(ctx.alliance) end
      assert Repo.aggregate(Alliance.ResultModel, :count) == 1
    end

    test "refuses to delete the organisation of an Alliance", ctx do
      %{org: org} = Repo.preload(ctx.alliance, :org)

      assert_raise Ecto.ConstraintError, fn -> Repo.delete(org) end
    end
  end

  # A second required task, of a tool that isn't at an Alliance, with the member's task
  defp add_required_task(%{assignment: %{workflow: workflow} = assignment, user: user}) do
    tool = Assignment.Factories.create_tool(Factories.insert!(:auth_node))
    tool_ref = Assignment.Factories.create_tool_ref(tool)
    item = Assignment.Factories.create_workflow_item(workflow, tool_ref, "Other task", 1)
    assignment = Repo.preload(assignment, [workflow: :items], force: true)
    member = assignment.crew |> Crew.Public.get_member(user) |> Repo.preload(:user)
    identifier = Assignment.Private.task_identifier(assignment, item, member)
    Crew.Factories.create_task(assignment.crew, member, identifier)
  end

  defp record_unavailable(ctx) do
    token = result_token(ctx.host_key, launch!(ctx), %{"status" => "unavailable"})
    {:ok, _} = Alliance.Public.record_result(token, @issuer)
  end

  defp participation_completed?(%{assignment: assignment, user: user}) do
    match?(
      %{completed_at: %NaiveDateTime{}},
      Assignment.Public.get_participation(assignment, user)
    )
  end

  defp participants(%{assignment: %{crew: crew}}), do: Crew.Public.count_participants(crew)

  describe "an unavailable result for a required task" do
    test "finishes the task, so the participant finishes the assignment", ctx do
      record_unavailable(ctx)

      assert Assignment.Public.required_tasks_finished?(
               ctx.assignment,
               Crew.Public.get_member(ctx.assignment.crew, ctx.user)
             )

      assert participation_completed?(ctx)
    end

    test "lets the participant carry on with the other tasks and finish the assignment", ctx do
      other_task = add_required_task(ctx)

      record_unavailable(ctx)

      refute participation_completed?(ctx)

      {:ok, _} = Crew.Public.complete_task(other_task)

      assert participation_completed?(ctx)
    end

    test "keeps the participant's spot and the reward reserved for them", ctx do
      %{assignment: %{info: info, fund_id: fund_id}, user: user} = ctx
      info |> Ecto.Changeset.change(subject_reward: 100) |> Repo.update!()

      assignment =
        Assignment.Public.get!(ctx.assignment.id, Assignment.Model.preload_graph(:down))

      Assignment.Public.add_participant!(assignment, user)
      reward_key = Assignment.Private.reward_idempotence_key(assignment, user)
      available = Fund.Model.amount_available(Fund.Public.get!(fund_id))

      record_unavailable(ctx)

      assert participants(ctx) == 1
      assert %Crew.MemberModel{expired: false} = Crew.Public.get_member(ctx.assignment.crew, user)
      assert Fund.Public.reward_has_outstanding_deposit?(reward_key)
      assert Fund.Model.amount_available(Fund.Public.get!(fund_id)) == available
    end

    test "leaves the task ended", ctx do
      record_unavailable(ctx)

      assert task_status(ctx.task) == :unavailable

      assert {:error, :task_ended} =
               Alliance.Public.launch(ctx.tool, Repo.reload!(ctx.task), ctx.user, @context)
    end

    test "is reported to AppSignal once, as an error with Next's own ids", ctx do
      with_mocks([
        {Appsignal, [:passthrough], [send_error: fn _error, _stacktrace, fun -> fun.(nil) end]},
        {Appsignal.Span, [:passthrough], [set_sample_data: fn span, _key, _value -> span end]}
      ]) do
        claims = launch!(ctx)
        unavailable = %{"status" => "unavailable"}

        {:ok, _} =
          Alliance.Public.record_result(result_token(ctx.host_key, claims, unavailable), @issuer)

        {:ok, _} =
          Alliance.Public.record_result(result_token(ctx.host_key, claims, unavailable), @issuer)

        {:ok, _} = Alliance.Public.record_result(result_token(ctx.host_key, claims), @issuer)

        assert_called_exactly(Appsignal.send_error(:_, :_, :_), 1)

        assert_called(
          Appsignal.send_error(
            %Alliance.UnavailableResultError{message: "Survey host reported unavailable"},
            [],
            :_
          )
        )

        tags = %{
          alliance_id: ctx.alliance.id,
          assignment_id: ctx.assignment.id,
          crew_task_id: ctx.task.id
        }

        assert_called_exactly(Appsignal.Span.set_sample_data(:_, "tags", tags), 1)
      end
    end
  end

  test "a completed result isn't reported to AppSignal", ctx do
    with_mock Appsignal, [:passthrough], send_error: fn _error, _stacktrace, _fun -> nil end do
      {:ok, _} = Alliance.Public.record_result(result_token(ctx.host_key, launch!(ctx)), @issuer)

      assert_not_called(Appsignal.send_error(:_, :_, :_))
    end
  end

  describe "I'm done (Assignment.Public.complete_participation/2)" do
    test "doesn't complete the participation while the Alliance's task has no result", ctx do
      assert {:error, :signed_result_required} =
               Assignment.Public.complete_participation(ctx.assignment, ctx.user)

      refute participation_completed?(ctx)
    end

    test "completes the participation after an unavailable result", ctx do
      add_required_task(ctx)
      record_unavailable(ctx)

      assert {:ok, %{completed_at: %NaiveDateTime{}}} =
               Assignment.Public.complete_participation(ctx.assignment, ctx.user)
    end

    test "completes the participation once the Alliance's completed result is in", ctx do
      {:ok, _} = Alliance.Public.record_result(result_token(ctx.host_key, launch!(ctx)), @issuer)

      assert {:ok, %{completed_at: %NaiveDateTime{}}} =
               Assignment.Public.complete_participation(ctx.assignment, ctx.user)
    end

    test "completes the participation with an optional Alliance task left open", ctx do
      ctx.assignment.workflow.items
      |> hd()
      |> Ecto.Changeset.change(required: false)
      |> Repo.update!()

      add_required_task(ctx)

      assert {:ok, %{completed_at: %NaiveDateTime{}}} =
               Assignment.Public.complete_participation(ctx.assignment, ctx.user)
    end
  end
end
