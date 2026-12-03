defmodule Systems.Feldspar.PublicTest do
  use Mica.DataCase

  import ExUnit.CaptureLog

  alias Mica.Factories
  alias Systems.Assignment
  alias Systems.Feldspar

  describe "warn_if_no_donation/4" do
    setup do
      # The test config logs errors only
      level = Logger.level()
      Logger.configure(level: :warning)

      on_exit(fn ->
        Logger.configure(level: level)
        Logger.reset_metadata()
      end)

      assignment = Assignment.Factories.create_assignment(31, 0, :online)
      item = Factories.insert!(:workflow_item, %{workflow: assignment.workflow, title: "Donate"})
      user = Factories.insert!(:member)
      Assignment.Public.add_participant!(assignment, user)

      %{assignment: assignment, item: item, user: user}
    end

    test "sets the assignment and task as Logger metadata, as the donate endpoint does", %{
      assignment: assignment,
      item: item,
      user: user
    } do
      capture_log(fn ->
        Feldspar.Public.warn_if_no_donation(assignment.id, item.id, user, :android)
      end)

      assert Logger.metadata()[:feldspar_assignment_id] == to_string(assignment.id)
      assert Logger.metadata()[:feldspar_task] == to_string(item.id)
    end

    test "without a user, logs nothing", %{assignment: assignment, item: item} do
      refute capture_log(fn ->
               Feldspar.Public.warn_if_no_donation(assignment.id, item.id, nil, :ios)
             end) =~ "Feldspar.NoDonation"
    end
  end
end
