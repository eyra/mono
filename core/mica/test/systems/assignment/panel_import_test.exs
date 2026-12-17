defmodule Systems.Assignment.PanelImportTest do
  @moduledoc """
  A panel's CSV import (panel contract §1.1, `core/docs/architecture/panels/csv-import.md`).
  """
  use Mica.DataCase, async: false

  alias Mica.Factories
  alias Mica.Repo
  alias Systems.Account
  alias Systems.Account.Auth.Centerdata
  alias Systems.Alliance
  alias Systems.Assignment
  alias Systems.Assignment.PanelImport
  alias Systems.Crew
  alias Systems.Org

  # A SaaS's template that offers the import: the Questionnaire template, opted in
  defmodule PanelTemplate do
    @behaviour Systems.Assignment.TemplateExtension

    defstruct [:id]

    def id, do: :panel_import_test
    def enabled?, do: true
    def tool_description(_special), do: nil

    defimpl Systems.Assignment.Template do
      alias Systems.Assignment

      @questionnaire %Assignment.TemplateQuestionnaire{id: :questionnaire}

      def title(_t), do: "Panel study"

      def tabs(_t) do
        @questionnaire
        |> Assignment.Template.tabs()
        |> Keyword.put(:participants, {"Participants", flags()})
      end

      defp flags, do: Assignment.Template.Flags.Participants.new(opt_in: [:panel_import])

      def workflow_config(_t), do: Assignment.Template.workflow_config(@questionnaire)
      def runtime_config(_t), do: Assignment.Template.runtime_config(@questionnaire)
      def currency(_t), do: Assignment.Template.currency(@questionnaire)
      def audience(_t), do: Assignment.Template.audience(@questionnaire)
    end
  end

  setup do
    account = Application.get_env(:mica, :account)
    previous = Mica.SaaS.put_composition(assignment_templates: [PanelTemplate])

    on_exit(fn ->
      Mica.SaaS.put_composition(previous)

      if account,
        do: Application.put_env(:mica, :account, account),
        else: Application.delete_env(:mica, :account)
    end)

    Application.put_env(:mica, :account,
      auth_methods: %{centerdata: %{satellite: true, provider: %{expose_sub: true}}}
    )

    org = Factories.insert!(:org_node, %{identifier: ["panel", "#{unique()}"]})
    assignment = panel_assignment(org)
    {:ok, panel} = PanelImport.panel(assignment)

    operator = Factories.insert!(:member)
    :ok = Mica.Authorization.assign_role(operator, assignment, :owner)
    :ok = Org.Public.add_member(org, operator)

    {:ok, org: org, assignment: assignment, panel: panel, operator: operator}
  end

  defp unique, do: System.unique_integer([:positive])

  defp insert_alliance(org, identity_provider \\ "centerdata") do
    %Alliance.Model{org: org}
    |> Alliance.Model.changeset(%{
      name: "Quest",
      identity_provider: identity_provider,
      launch_url: "https://quest.example.org/launch",
      audience: "https://quest-#{unique()}.example.org",
      issuer: "https://quest-#{unique()}.example.org",
      result_jwks_url: "https://quest.example.org/.well-known/jwks.json"
    })
    |> Repo.insert!()
  end

  # An assignment whose questionnaire task goes to an Alliance with the given sign-in, from a
  # template that offers the import
  defp panel_assignment(org, identity_provider \\ "centerdata") do
    alliance = insert_alliance(org, identity_provider)
    assignment = Assignment.Factories.create_questionnaire_assignment()
    [%{tool_ref: %{alliance_tool: tool}}] = assignment.workflow.items
    tool |> Ecto.Changeset.change(alliance_id: alliance.id) |> Repo.update!()
    assignment |> Ecto.Changeset.change(special: PanelTemplate.id()) |> Repo.update!()
  end

  # The change applied (`PanelImport.report/1`)
  defp import!(assignment, panel, csv) do
    {:ok, rows} = PanelImport.parse(csv)
    {:ok, applied} = PanelImport.commit(assignment, panel, rows)
    applied
  end

  defp user_by_sub(sub), do: Centerdata.get_user_by_sub(sub)

  defp member(assignment, sub) do
    Crew.Public.get_member_including_expired(assignment.crew, user_by_sub(sub))
  end

  defp label(assignment, sub), do: member(assignment, sub).label

  # The participant opens their work: a task of theirs, started or not
  defp open!(assignment, sub, opts \\ []) do
    member = member(assignment, sub) |> Repo.preload(:user)
    [item] = assignment.workflow.items
    identifier = Assignment.Private.task_identifier(assignment, item, member)
    Crew.Factories.create_task(assignment.crew, member, identifier, opts)
  end

  defp start!(assignment, sub) do
    {:ok, _} = assignment |> open!(sub) |> Crew.Public.start_task()
  end

  describe "parse/1" do
    test "reads sub and label in any column order, with a BOM and CRLF" do
      assert {:ok, [%{sub: "111", label: "batch A"}, %{sub: "222", label: nil}]} =
               PanelImport.parse("\uFEFFlabel,sub\r\nbatch A,111\r\n,222\r\n")
    end

    test "reads a file with only a sub column, skipping blank lines" do
      assert {:ok, [%{sub: "111", label: nil}, %{sub: "a.b_c-2", label: nil}]} =
               PanelImport.parse("sub\n111\n\na.b_c-2\n\n")
    end

    test "reads a quoted label with a comma and a line break" do
      assert {:ok, [%{sub: "111", label: "Jan, Piet\nKlaas"}]} =
               PanelImport.parse("sub,label\n111,\"Jan, Piet\nKlaas\"\n")
    end

    test "rejects a file without a sub column" do
      assert {:error, [%{row: nil, reason: :missing_sub_column}]} =
               PanelImport.parse("label\nbatch A\n")
    end

    test "ignores extra columns, such as email: reads the file as if they weren't there" do
      without = "sub,label\n111,batch A\n222,\n"
      with_extra = "email,sub,label,note\njan@example.nl,111,batch A,x\n,222,,\n"

      assert {:ok, [%{sub: "111", label: "batch A"}, %{sub: "222", label: nil}]} =
               PanelImport.parse(with_extra)

      assert PanelImport.parse(with_extra) == PanelImport.parse(without)
    end

    test "rejects a repeated column" do
      assert {:error, [%{row: nil, reason: :repeated_column, value: "sub"}]} =
               PanelImport.parse("sub,sub\n111,222\n")
    end

    test "lists every bad row: an empty sub, a sub sign-in would refuse, a duplicate, a row of the wrong width" do
      csv = "sub,label\n111,a\n,b\n12 3,c\n111,d\n444\n"

      assert {:error,
              [
                %{row: 3, reason: :empty_sub},
                %{row: 4, reason: :invalid_sub, value: "12 3"},
                %{row: 5, reason: :duplicate_sub, value: "111"},
                %{row: 6, reason: :wrong_field_count}
              ]} = PanelImport.parse(csv)
    end

    test "rejects a file that isn't UTF-8" do
      assert {:error, [%{reason: :not_utf8}]} = PanelImport.parse("sub,label\n111,caf\xE9\n")
    end

    test "rejects an empty file" do
      assert {:error, [%{reason: :no_header}]} = PanelImport.parse("")
    end

    test "rejects a sub too long for any sign-in, and a sub listed again in other letter case" do
      too_long = String.duplicate("1", 63)
      csv = "sub\n#{String.duplicate("1", 62)}\n#{too_long}\nAb1\naB1\n"

      assert {:error,
              [
                %{row: 3, reason: :invalid_sub, value: ^too_long},
                %{row: 5, reason: :duplicate_sub, value: "aB1"}
              ]} = PanelImport.parse(csv)
    end

    test "rejects a file of more than 50,000 members" do
      csv = "sub\n" <> Enum.map_join(1..50_001, "\n", &"m#{&1}")
      assert {:error, [%{reason: :too_many_rows, value: "50000"}]} = PanelImport.parse(csv)
    end
  end

  describe "panel/1" do
    test "is the sign-in of the Alliance the assignment's questionnaire goes to", %{
      org: %{id: org_id},
      panel: panel
    } do
      assert panel == %{method: :centerdata, org_id: org_id}
    end

    test "is none for an assignment without a task at an Alliance" do
      assert {:error, :no_panel} =
               PanelImport.panel(Assignment.Factories.create_questionnaire_assignment())
    end

    test "is none when the Alliance's sign-in isn't a panel's" do
      Application.put_env(:mica, :account,
        auth_methods: %{
          centerdata: %{satellite: true, provider: %{expose_sub: true}},
          google: %{satellite: true, provider: %{}}
        }
      )

      org = Factories.insert!(:org_node, %{identifier: ["google", "#{unique()}"]})
      assert {:error, :no_panel} = PanelImport.panel(panel_assignment(org, "google"))
    end

    test "is refused for an assignment whose questionnaires go to two panels", %{
      assignment: assignment
    } do
      other_org = Factories.insert!(:org_node, %{identifier: ["other", "#{unique()}"]})
      tool = Assignment.Factories.create_tool(Factories.insert!(:auth_node))

      tool
      |> Ecto.Changeset.change(alliance_id: insert_alliance(other_org).id)
      |> Repo.update!()

      Assignment.Factories.create_workflow_item(
        assignment.workflow,
        Assignment.Factories.create_tool_ref(tool),
        "Second questionnaire",
        1
      )

      assert {:error, :several_panels} = PanelImport.panel(assignment)
    end
  end

  describe "may_import?/3" do
    test "only an operator of the assignment who is a member of the panel's organisation", %{
      org: org,
      assignment: assignment,
      panel: panel,
      operator: operator
    } do
      assert PanelImport.may_import?(operator, assignment, panel)

      owner_outside_org = Factories.insert!(:member)
      :ok = Mica.Authorization.assign_role(owner_outside_org, assignment, :owner)
      refute PanelImport.may_import?(owner_outside_org, assignment, panel)

      org_member = Factories.insert!(:member)
      :ok = Org.Public.add_member(org, org_member)
      refute PanelImport.may_import?(org_member, assignment, panel)

      refute PanelImport.may_import?(nil, assignment, panel)
    end

    test "only where the assignment's template offers the import", %{
      assignment: assignment,
      panel: panel,
      operator: operator
    } do
      questionnaire =
        assignment |> Ecto.Changeset.change(special: :questionnaire) |> Repo.update!()

      refute PanelImport.may_import?(operator, questionnaire, panel)
    end
  end

  describe "commit/3" do
    test "enrolls a member Next hasn't seen with a user of their own, found by sub", ctx do
      import!(ctx.assignment, ctx.panel, "sub,label\n111,batch A\n")

      user = user_by_sub("111")
      assert Account.Auth.enrolled_address?(user.email)
      assert String.ends_with?(user.email, "@centerdata.enrolled.invalid")
      assert is_nil(user.confirmed_at)
      refute user.creator
      assert [%Centerdata.UserModel{sub: "111", email: nil}] = Repo.all(Centerdata.UserModel)

      assert %Crew.MemberModel{expired: false} = member(ctx.assignment, "111")
      assert [%{user_id: user_id}] = Assignment.Public.list_participants(ctx.assignment)
      assert user_id == user.id
      assert label(ctx.assignment, "111") == "batch A"
    end

    test "enrolls a member who already has a user, and changes nothing about that user", ctx do
      existing = Factories.insert!(:member, %{email: "jan+222@example.nl"})
      Repo.insert!(%Centerdata.UserModel{user: existing, sub: "222", email: "jan@example.nl"})
      before = Repo.reload!(existing)
      users = Repo.aggregate(Account.User, :count)

      import!(ctx.assignment, ctx.panel, "sub,label\n222,family\n")

      assert Repo.reload!(existing) == before
      assert %Crew.MemberModel{expired: false, user_id: user_id} = member(ctx.assignment, "222")
      assert user_id == existing.id
      assert Repo.aggregate(Account.User, :count) == users
      assert [%Centerdata.UserModel{email: "jan@example.nl"}] = Repo.all(Centerdata.UserModel)
    end

    test "never finds a member by email", ctx do
      researcher = Factories.insert!(:member, %{email: "333@centerdata.example"})

      import!(ctx.assignment, ctx.panel, "sub\n333\n")

      refute user_by_sub("333").id == researcher.id
    end

    test "changes nothing the second time the same file is imported", ctx do
      csv = "sub,label\n111,a\n222,b\n"
      import!(ctx.assignment, ctx.panel, csv)
      users = Repo.aggregate(Account.User, :count)
      members = Repo.aggregate(Crew.MemberModel, :count)

      second = import!(ctx.assignment, ctx.panel, csv)

      assert Map.delete(second, "subs") == %{
               "added" => 0,
               "reactivated" => 0,
               "relabeled" => 0,
               "unchanged" => 2,
               "ended" => 0,
               "deactivated" => 0,
               "kept_started" => 0
             }

      assert Enum.all?(Map.values(second["subs"]), &(&1 == []))

      assert Repo.aggregate(Account.User, :count) == users
      assert Repo.aggregate(Crew.MemberModel, :count) == members
    end

    test "deactivates a participant the file leaves out, keeps one who started, and makes a listed one active again",
         ctx do
      import!(ctx.assignment, ctx.panel, "sub\n111\n222\n")
      start!(ctx.assignment, "222")

      left_out = import!(ctx.assignment, ctx.panel, "sub\n")

      assert %{"deactivated" => 1, "kept_started" => 1} = left_out
      assert %Crew.MemberModel{expired: true} = member(ctx.assignment, "111")
      assert %Crew.MemberModel{expired: false} = member(ctx.assignment, "222")

      listed_again = import!(ctx.assignment, ctx.panel, "sub\n111\n222\n")

      assert %{"reactivated" => 1, "unchanged" => 1, "added" => 0} = listed_again
      assert %Crew.MemberModel{expired: false} = member(ctx.assignment, "111")
      assert Repo.aggregate(Crew.MemberModel, :count) == 2
    end

    test "updates a participant's label", ctx do
      import!(ctx.assignment, ctx.panel, "sub,label\n111,old\n")

      relabeled = import!(ctx.assignment, ctx.panel, "sub,label\n111,new\n")

      assert %{"relabeled" => 1} = relabeled
      assert label(ctx.assignment, "111") == "new"
    end

    test "keeps a participant left out who opened their work or signed the consent, without starting",
         ctx do
      agreement = Factories.insert!(:consent_agreement)

      assignment =
        ctx.assignment
        |> Ecto.Changeset.change(consent_agreement_id: agreement.id)
        |> Repo.update!()

      import!(assignment, ctx.panel, "sub\n111\n222\n333\n")
      open!(assignment, "111")
      revision = Factories.insert!(:consent_revision, %{agreement: agreement})
      Factories.insert!(:consent_signature, %{revision: revision, user: user_by_sub("222")})

      import = import!(assignment, ctx.panel, "sub\n")

      assert %{"kept_started" => 2, "deactivated" => 1} = import

      assert %{"kept_started" => ["111", "222"], "deactivated" => ["333"]} = import["subs"]

      assert %Crew.MemberModel{expired: false} = member(assignment, "111")
      assert %Crew.MemberModel{expired: false} = member(assignment, "222")
    end

    test "leaves a listed participation that ended another way as it is: declined, rejected after finishing, screened out",
         ctx do
      import!(ctx.assignment, ctx.panel, "sub\n111\n222\n333\n")

      Assignment.Public.expire_member(ctx.assignment, user_by_sub("111"))

      completed = open!(ctx.assignment, "222", status: :completed)
      Assignment.Public.expire_member(ctx.assignment, user_by_sub("222"))

      unavailable = open!(ctx.assignment, "333", status: :unavailable)
      {:ok, _} = Assignment.Public.release_member_after_unavailable(ctx.assignment, unavailable)

      again = import!(ctx.assignment, ctx.panel, "sub\n111\n222\n333\n")

      assert %{"ended" => 3, "reactivated" => 0} = again
      assert %{"ended" => ["111", "222", "333"]} = again["subs"]

      for sub <- ["111", "222", "333"],
          do: assert(%Crew.MemberModel{expired: true} = member(ctx.assignment, sub))

      assert %Crew.TaskModel{status: :completed} = Repo.reload!(completed)
      assert %Crew.TaskModel{status: :unavailable} = Repo.reload!(unavailable)
    end

    test "leaves a participant an import deactivated as it is when they joined again another way and their participation ended",
         ctx do
      import!(ctx.assignment, ctx.panel, "sub\n111\n")
      import!(ctx.assignment, ctx.panel, "sub\n")
      user = user_by_sub("111")

      # They join through the assignment's link, finish, and their contribution is rejected
      {:ok, _} = Assignment.Public.add_participant!(ctx.assignment, user)
      completed = open!(ctx.assignment, "111", status: :completed)
      Assignment.Public.expire_member(ctx.assignment, user)

      again = import!(ctx.assignment, ctx.panel, "sub\n111\n")

      assert %{"ended" => 1, "reactivated" => 0} = again
      assert %Crew.MemberModel{expired: true} = member(ctx.assignment, "111")
      assert %Crew.TaskModel{status: :completed} = Repo.reload!(completed)
    end

    test "refuses a sub that differs only in letter case from a known member's", ctx do
      import!(ctx.assignment, ctx.panel, "sub\nAb1\n")
      {:ok, rows} = PanelImport.parse("sub\nx1\naB1\n")

      assert {:error, [%{row: 3, reason: :case_conflict, value: "aB1"}]} =
               PanelImport.check(ctx.panel, rows)

      assert {:error, [%{reason: :case_conflict}]} =
               PanelImport.commit(ctx.assignment, ctx.panel, rows)

      assert Centerdata.get_user_by_sub("aB1") == nil
      assert %Crew.MemberModel{expired: false} = member(ctx.assignment, "Ab1")
    end

    test "a participant's page that read them before an import deactivated them creates no task",
         ctx do
      import!(ctx.assignment, ctx.panel, "sub\n111\n")
      user = user_by_sub("111")
      stale = member(ctx.assignment, "111")
      [item] = ctx.assignment.workflow.items
      identifier = Assignment.Private.task_identifier(ctx.assignment, item, stale)

      import!(ctx.assignment, ctx.panel, "sub\n")

      assert Crew.Public.create_member_task(ctx.assignment.crew, stale, user, identifier) == nil
      assert Crew.Public.get_task(ctx.assignment.crew, identifier) == nil

      import!(ctx.assignment, ctx.panel, "sub\n111\n")
      active = member(ctx.assignment, "111")

      assert %Crew.TaskModel{expired: false} =
               Crew.Public.create_member_task(ctx.assignment.crew, active, user, identifier)
    end

    test "a participant's page that read them before an import deactivated them shows no work",
         ctx do
      import!(ctx.assignment, ctx.panel, "sub\n111\n")
      user = user_by_sub("111")
      stale = member(ctx.assignment, "111")

      import!(ctx.assignment, ctx.panel, "sub\n")

      assert Assignment.CrewTaskHelpers.build_member_work_items(ctx.assignment, stale, user) == []
    end

    test "checks again at commit who started: one who started after the preview is kept", ctx do
      import!(ctx.assignment, ctx.panel, "sub\n111\n")
      {:ok, rows} = PanelImport.parse("sub\n")
      previewed = PanelImport.preview(ctx.assignment, ctx.panel, rows)
      assert %{"deactivated" => 1, "kept_started" => 0} = previewed

      start!(ctx.assignment, "111")

      assert {:ok, %{"deactivated" => 0, "kept_started" => 1}} =
               PanelImport.commit(ctx.assignment, ctx.panel, rows)

      assert %Crew.MemberModel{expired: false} = member(ctx.assignment, "111")
    end

    test "leaves participants alone who aren't the panel's members", ctx do
      outsider = Factories.insert!(:member)
      Assignment.Public.add_participant!(ctx.assignment, outsider)

      import!(ctx.assignment, ctx.panel, "sub\n111\n")

      assert %Crew.MemberModel{expired: false} =
               Crew.Public.get_member_including_expired(ctx.assignment.crew, outsider)
    end
  end

  # The participant column of the export, a row per participant
  defp export_ids(assignment) do
    [_header | rows] = Assignment.Controller.progress_csv_data(assignment)
    Enum.map(rows, &(&1 |> String.split(",") |> hd()))
  end

  # The participant export and the names of donated files use the same id
  # (`Assignment.Public.participant_identifier/2`)
  describe "the id the assignment's data knows a member by" do
    test "is the sub at the panel for a member the import enrolled", ctx do
      import!(ctx.assignment, ctx.panel, "sub,label\na.1,batch A\n")
      user = user_by_sub("a.1")

      assert {:ok, "a.1"} = Assignment.Public.participant_identifier(ctx.assignment, user)
      assert ["a.1"] = export_ids(ctx.assignment)
    end

    test "stays the sub after an import deactivated the member and another reactivated them",
         ctx do
      import!(ctx.assignment, ctx.panel, "sub\n111\n")
      import!(ctx.assignment, ctx.panel, "sub\n222\n")
      user = user_by_sub("111")

      assert %Crew.MemberModel{expired: true} = member(ctx.assignment, "111")
      assert {:ok, "111"} = Assignment.Public.participant_identifier(ctx.assignment, user)

      import!(ctx.assignment, ctx.panel, "sub,label\n111,back\n")

      assert %Crew.MemberModel{expired: false} = member(ctx.assignment, "111")
      assert {:ok, "111"} = Assignment.Public.participant_identifier(ctx.assignment, user)
      assert "111" in export_ids(ctx.assignment)
    end

    # The sub lives in the satellite only: how the member joined doesn't matter
    test "is the sub at the panel for a member who joined another way, on any assignment",
         ctx do
      {:ok, %{user: user}} = Account.Auth.enroll_member(:centerdata, "999")
      Assignment.Public.add_participant!(ctx.assignment, user)
      # An assignment without a panel, where they also have an affiliate identifier
      other = Assignment.Factories.create_assignment_with_affiliate()
      Assignment.Public.add_participant!(other, user)
      Assignment.Factories.add_affiliate_user(other, user, "affiliate-1")

      assert {:ok, "999"} = Assignment.Public.participant_identifier(ctx.assignment, user)
      assert ["999"] == export_ids(ctx.assignment)
      assert {:ok, "999"} = Assignment.Public.participant_identifier(other, user)
      assert [%{external_id: "999"}] = Assignment.Public.list_participants(other)
    end

    test "stays the sub when a later import lists, deactivates and reactivates them", ctx do
      {:ok, %{user: user}} = Account.Auth.enroll_member(:centerdata, "999")
      Assignment.Public.add_participant!(ctx.assignment, user)

      import!(ctx.assignment, ctx.panel, "sub,label\n999,batch A\n")

      assert label(ctx.assignment, "999") == "batch A"
      assert {:ok, "999"} = Assignment.Public.participant_identifier(ctx.assignment, user)

      import!(ctx.assignment, ctx.panel, "sub\n111\n")
      import!(ctx.assignment, ctx.panel, "sub\n999\n")

      assert %Crew.MemberModel{expired: false} = member(ctx.assignment, "999")
      assert {:ok, "999"} = Assignment.Public.participant_identifier(ctx.assignment, user)
    end

    # Removing the satellite (account deletion, d-0964; a sign-in transfer to another
    # provider) must leave no copy of the sub behind
    test "falls back to the crew member id once the satellite is deleted, and no sub is left anywhere",
         ctx do
      sub = "gone-#{unique()}"
      import!(ctx.assignment, ctx.panel, "sub,label\n#{sub},batch A\n")
      user = user_by_sub(sub)
      {:ok, public_id} = Assignment.Public.participant_id(ctx.assignment, user)

      assert ["centerdata_user"] == Mica.StoredValues.tables_holding(sub)

      {:ok, _} = Account.Auth.remove_auth_methods(user)

      assert [] == Mica.StoredValues.columns_holding(sub)
      assert {:ok, ^public_id} = Assignment.Public.participant_identifier(ctx.assignment, user)
      assert [to_string(public_id)] == export_ids(ctx.assignment)
    end
  end

  describe "a participant's label and deactivation" do
    test "are kept on their crew member, without a table of their own", ctx do
      import!(ctx.assignment, ctx.panel, "sub,label\n111,batch A\n")
      import!(ctx.assignment, ctx.panel, "sub\n")

      assert %Crew.MemberModel{expired: true, label: "batch A", deactivated_at: %DateTime{}} =
               member(ctx.assignment, "111")

      import!(ctx.assignment, ctx.panel, "sub,label\n111,back\n")

      assert %Crew.MemberModel{expired: false, label: "back", deactivated_at: nil} =
               member(ctx.assignment, "111")
    end

    test "an import deactivated is cleared when they join again another way", ctx do
      import!(ctx.assignment, ctx.panel, "sub\n111\n")
      import!(ctx.assignment, ctx.panel, "sub\n")

      {:ok, _} = Assignment.Public.add_participant!(ctx.assignment, user_by_sub("111"))

      assert %Crew.MemberModel{expired: false, deactivated_at: nil} =
               member(ctx.assignment, "111")
    end
  end
end
