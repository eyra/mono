defmodule Systems.Storage.EndpointUpdatedAtTest do
  use Mica.DataCase, async: false
  use Oban.Testing, repo: Mica.Repo

  @moduletag :capture_log

  import Frameworks.Signal.TestHelper

  alias Frameworks.Concept.Leaf
  alias Systems.Storage
  alias Systems.Storage.BuiltIn.LocalFS

  setup do
    isolate_signals()

    initial_config = Application.get_env(:mica, Systems.Storage.BuiltIn)
    Application.put_env(:mica, Systems.Storage.BuiltIn, special: LocalFS)

    folder = "project_node=#{System.unique_integer([:positive])}"

    on_exit(fn ->
      Application.put_env(:mica, Systems.Storage.BuiltIn, initial_config)
      File.rm_rf!(Path.join(LocalFS.get_root_path(), folder))
    end)

    {:ok, endpoint} =
      Storage.Public.prepare_endpoint(:builtin, %{key: folder}) |> Mica.Repo.insert()

    %{endpoint: endpoint}
  end

  defp donate(endpoint, identifier) do
    meta_data = %{remote_ip: "127.0.0.1", identifier: identifier}
    storage_info = Storage.Public.storage_info(endpoint)
    assert {:ok, _} = Storage.Public.store(endpoint, storage_info, "{}", meta_data)
    Oban.drain_queue(queue: Storage.Private.storage_delivery_queue())
  end

  defp card_info(endpoint) do
    [info] = Leaf.info(endpoint, "Etc/UTC")
    info
  end

  defp backdate_events(endpoint, days) do
    import Ecto.Query
    past = NaiveDateTime.add(NaiveDateTime.utc_now(), -days * 86_400)
    event = Systems.Monitor.Public.event({endpoint, :files})

    from(e in Systems.Monitor.EventModel, where: e.identifier == ^event)
    |> Mica.Repo.update_all(set: [inserted_at: past])
  end

  test "the card shows no info before the first donation", %{endpoint: endpoint} do
    assert Storage.EndpointModel.updated_at(endpoint) == nil
    assert [] = Leaf.info(endpoint, "Etc/UTC")
  end

  test "the card shows when the last donation arrived", %{endpoint: endpoint} do
    donate(endpoint, [[:participant, 1]])

    assert %NaiveDateTime{} = Storage.EndpointModel.updated_at(endpoint)
    assert card_info(endpoint) =~ ~r/^Updated at: .*\d{2}:\d{2}$/
  end

  test "a donation that overwrites the same key moves the date and adds no count", %{
    endpoint: endpoint
  } do
    donate(endpoint, [[:participant, 1]])
    backdate_events(endpoint, 3)
    first = Storage.EndpointModel.updated_at(endpoint)

    donate(endpoint, [[:participant, 1]])

    assert NaiveDateTime.compare(Storage.EndpointModel.updated_at(endpoint), first) == :gt
    assert Storage.Public.file_count(endpoint) == 1
    assert [_] = Leaf.info(endpoint, "Etc/UTC")
  end

  test "an older date shows short weekday and month, and the time", %{endpoint: endpoint} do
    donate(endpoint, [[:participant, 1]])
    backdate_events(endpoint, 20)

    assert card_info(endpoint) =~
             ~r/^Updated at: [A-Z][a-z]{2}, [A-Z][a-z]{2} +\d+ at \d{2}:\d{2}$/
  end

  test "Empty moves the date", %{endpoint: endpoint} do
    donate(endpoint, [[:participant, 1]])
    backdate_events(endpoint, 3)
    first = Storage.EndpointModel.updated_at(endpoint)

    assert {:ok, _} = Storage.Public.delete_files(endpoint)

    assert NaiveDateTime.compare(Storage.EndpointModel.updated_at(endpoint), first) == :gt
  end

  describe "time zone" do
    defp set_event_time(endpoint, naive) do
      import Ecto.Query
      event = Systems.Monitor.Public.event({endpoint, :files})

      from(e in Systems.Monitor.EventModel, where: e.identifier == ^event)
      |> Mica.Repo.update_all(set: [inserted_at: naive])
    end

    test "an event just after the spring clock change shows Amsterdam time", %{
      endpoint: endpoint
    } do
      donate(endpoint, [[:participant, 1]])
      set_event_time(endpoint, ~N[2026-03-29 02:30:00])

      assert [info] = Leaf.info(endpoint, "Europe/Amsterdam")
      assert info =~ ~r/^Updated at: Sun, Mar +29 at 04:30$/
    end

    test "an event on the autumn clock change day shows Amsterdam time", %{endpoint: endpoint} do
      donate(endpoint, [[:participant, 1]])
      set_event_time(endpoint, ~N[2026-10-25 01:30:00])

      assert [info] = Leaf.info(endpoint, "Europe/Amsterdam")
      assert info =~ ~r/^Updated at: Sun, Oct +25 at 02:30$/
    end

    test "an unknown time zone falls back to UTC", %{endpoint: endpoint} do
      donate(endpoint, [[:participant, 1]])
      set_event_time(endpoint, ~N[2026-06-01 10:00:00])

      assert [info] = Leaf.info(endpoint, "Etc/Unknown")
      assert info =~ ~r/^Updated at: Mon, Jun +1 at 10:00$/
    end
  end
end
