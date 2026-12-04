defmodule Systems.Storage.DeliveryTest do
  use Mica.DataCase, async: false
  use Oban.Testing, repo: Mica.Repo

  @moduletag :capture_log

  import Mox
  import Mock
  import Frameworks.Signal.TestHelper

  alias Frameworks.Utility.OutboundUrl
  alias Systems.Storage.Delivery
  alias Systems.Feldspar.DataDonationFolder
  alias Systems.Storage.BuiltIn.Backend
  alias Systems.Storage.BuiltIn.MockSpecial
  alias Systems.Storage.Yoda

  # Force module load to register atom in atom table
  require Backend
  require Yoda.Backend

  setup :verify_on_exit!

  setup do
    # Isolate signals to prevent side effects during testing
    isolate_signals()

    # Configure mock backend
    initial_config = Application.get_env(:mica, Systems.Storage.BuiltIn)
    Application.put_env(:mica, Systems.Storage.BuiltIn, special: MockSpecial)

    # Clean up test data donation directory
    data_donation_path = Application.get_env(:mica, :feldspar_data_donation)[:path]
    File.rm_rf(data_donation_path)

    on_exit(fn ->
      Application.put_env(:mica, Systems.Storage.BuiltIn, initial_config)
      File.rm_rf(data_donation_path)
    end)

    :ok
  end

  describe "perform/1 with file_id" do
    test "fetches file and delivers on success" do
      # Create data donation file with explicit file_id (matching S3 filename format)
      data = "test donation data"
      file_id = "participant=1_key=test.json"
      {:ok, %{id: ^file_id}} = DataDonationFolder.store(data, file_id)

      # Verify file exists
      assert {:ok, ^data} = DataDonationFolder.read(file_id)

      # Mock successful delivery
      expect(MockSpecial, :store, fn _folder, _filename, received_data ->
        assert received_data == data
        :ok
      end)

      # Create job args with file_id
      args = %{
        "file_id" => file_id,
        "endpoint_id" => 1,
        "backend" => "Elixir.Systems.Storage.BuiltIn.Backend",
        "special" => %{"key" => "assignment=1"},
        "meta_data" => %{"identifier" => [[:participant, 1]]}
      }

      # Perform job
      assert :ok = perform_job(Delivery, args)

      # File remains for cleanup worker to handle later
      assert {:ok, ^data} = DataDonationFolder.read(file_id)
    end

    test "returns error on delivery failure" do
      # Create data donation file
      data = "test data for retry"
      file_id = "participant=2_key=retry.json"
      {:ok, %{id: ^file_id}} = DataDonationFolder.store(data, file_id)

      # Mock failed delivery
      expect(MockSpecial, :store, fn _folder, _filename, _data ->
        {:error, "S3 connection failed"}
      end)

      args = %{
        "file_id" => file_id,
        "endpoint_id" => 1,
        "backend" => "Elixir.Systems.Storage.BuiltIn.Backend",
        "special" => %{"key" => "assignment=1"},
        "meta_data" => %{"identifier" => []}
      }

      # Job should return error for retry
      assert {:error, _} = perform_job(Delivery, args)
    end

    test "discards job if file not found" do
      # Non-existent file ID
      args = %{
        "file_id" => "nonexistent_file_id",
        "endpoint_id" => 1,
        "backend" => "Elixir.Systems.Storage.BuiltIn.Backend",
        "special" => %{"key" => "assignment=1"},
        "meta_data" => %{"identifier" => []}
      }

      # Job should be discarded (not retried)
      assert {:discard, reason} = perform_job(Delivery, args)
      assert reason =~ "not found"
    end
  end

  describe "perform/1 with the Yoda backend" do
    # Exercise local HTTP responses without the production URL guard rejecting Bypass.
    setup_with_mocks([
      {OutboundUrl, [:passthrough], [request: &:hackney.request/5]}
    ]) do
      :ok
    end

    setup do
      bypass = Bypass.open()
      file_id = "participant=3_key=yoda.json"
      {:ok, %{id: ^file_id}} = DataDonationFolder.store("yoda donation data", file_id)

      args = %{
        "file_id" => file_id,
        "endpoint_id" => 1,
        "backend" => "Elixir.Systems.Storage.Yoda.Backend",
        "special" => %{
          "user" => "researcher",
          "password" => "secret",
          "url" => "http://localhost:#{bypass.port}/folder"
        },
        "meta_data" => %{"identifier" => [[:participant, 3]]}
      }

      %{bypass: bypass, args: args}
    end

    test "is delivered when Yoda answers 201", %{bypass: bypass, args: args} do
      Bypass.expect_once(bypass, "PUT", "/folder/participant=3.json", fn conn ->
        Plug.Conn.resp(conn, 201, "")
      end)

      assert :ok = perform_job(Delivery, args)
      assert_signal_dispatched({:storage_delivery, :delivered})
    end

    for status <- [401, 500] do
      test "is not delivered when Yoda answers #{status}", %{bypass: bypass, args: args} do
        Bypass.expect_once(bypass, "PUT", "/folder/participant=3.json", fn conn ->
          Plug.Conn.resp(conn, unquote(status), "")
        end)

        assert {:error, {:http_status, unquote(status)}} = perform_job(Delivery, args)
        refute_signal_dispatched({:storage_delivery, :delivered})
      end
    end
  end

  describe "perform/1 giving up" do
    import ExUnit.CaptureLog

    @secret "endpoint-secret"

    setup do
      file_id = "participant=4_key=gave-up.json"
      {:ok, %{id: ^file_id}} = DataDonationFolder.store("donation data", file_id)

      args = %{
        "file_id" => file_id,
        "endpoint_id" => 42,
        "backend" => "Elixir.Systems.Storage.BuiltIn.Backend",
        "special" => %{"key" => "assignment=1", "secret_access_key" => @secret},
        "meta_data" => %{"identifier" => [[:participant, 4]]}
      }

      %{args: args}
    end

    defp job(args, id, opts \\ []), do: %{build_job(Delivery, args, opts) | id: id}

    defp gave_up_lines(log) do
      log
      |> String.split("\n")
      |> Enum.filter(&String.contains?(&1, "[Storage.Delivery] gave up"))
    end

    test "logs once at error level when the last attempt fails", %{args: args} do
      expect(MockSpecial, :store, fn _folder, _filename, _data ->
        {:error, "denied with #{@secret}"}
      end)

      log =
        capture_log([level: :error], fn ->
          assert {:error, _} = perform_job(job(args, 812, attempt: 3))
        end)

      assert [line] = gave_up_lines(log)
      assert line =~ "[error]"

      assert line =~
               "[Storage.Delivery] gave up after 3 attempts: delivery error (job 812, storage endpoint 42)"

      refute line =~ @secret
    end

    test "logs once at error level when the last attempt raises", %{args: args} do
      expect(MockSpecial, :store, fn _folder, _filename, _data ->
        raise "denied with #{@secret}"
      end)

      log =
        capture_log([level: :error], fn ->
          assert_raise RuntimeError, fn ->
            perform_job(job(args, 813, attempt: 3))
          end
        end)

      assert [line] = gave_up_lines(log)
      assert line =~ "[error]"

      assert line =~
               "[Storage.Delivery] gave up after 3 attempts: exception RuntimeError (job 813, storage endpoint 42)"

      refute line =~ @secret
    end

    test "logs once when the file is not found", %{args: args} do
      args = Map.put(args, "file_id", "nonexistent_file_id")

      log =
        capture_log([level: :error], fn ->
          assert {:discard, _} = perform_job(job(args, 814))
        end)

      assert [line] = gave_up_lines(log)

      assert line =~
               "[Storage.Delivery] gave up after 1 attempt: file not found (job 814, storage endpoint 42)"
    end

    test "does not log when an earlier attempt fails", %{args: args} do
      expect(MockSpecial, :store, 2, fn _folder, _filename, _data ->
        {:error, "unavailable"}
      end)

      log =
        capture_log(fn ->
          assert {:error, _} = perform_job(Delivery, args, attempt: 1)
          assert {:error, _} = perform_job(Delivery, args, attempt: 2)
        end)

      assert [] = gave_up_lines(log)
    end

    test "does not log when an earlier attempt raises", %{args: args} do
      expect(MockSpecial, :store, fn _folder, _filename, _data -> raise "unavailable" end)

      log =
        capture_log(fn ->
          assert_raise RuntimeError, fn -> perform_job(Delivery, args, attempt: 2) end
        end)

      assert [] = gave_up_lines(log)
    end

    test "does not log when the last attempt succeeds", %{args: args} do
      expect(MockSpecial, :store, fn _folder, _filename, _data -> :ok end)

      log = capture_log(fn -> assert :ok = perform_job(Delivery, args, attempt: 3) end)

      assert [] = gave_up_lines(log)
    end
  end

  describe "perform/1 with legacy data field" do
    test "supports legacy jobs with data directly in args" do
      data = "legacy donation data"

      # Mock successful delivery
      expect(MockSpecial, :store, fn _folder, _filename, received_data ->
        assert received_data == data
        :ok
      end)

      # Legacy job args with data field instead of file_id
      args = %{
        "endpoint_id" => 1,
        "backend" => "Elixir.Systems.Storage.BuiltIn.Backend",
        "special" => %{"key" => "assignment=1"},
        "data" => data,
        "meta_data" => %{"identifier" => [[:participant, 1]]}
      }

      # Should work with legacy format
      assert :ok = perform_job(Delivery, args)
    end
  end
end
