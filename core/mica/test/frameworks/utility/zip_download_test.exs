defmodule Frameworks.Utility.ZipDownloadTest do
  # Mocks Appsignal, which every process shares.
  use ExUnit.Case, async: false

  import Mock

  alias Frameworks.Utility.ZipDownload

  test "reports an error while streaming to AppSignal and re-raises it" do
    conn =
      :get
      |> Plug.Test.conn("/storage/1/export")
      |> Plug.Conn.put_private(:phoenix_controller, Systems.Storage.Controller)
      |> Plug.Conn.put_private(:phoenix_action, :export)

    stream = Stream.map([:file], fn :file -> raise "download failed" end)

    with_mock Appsignal, [:passthrough], [] do
      assert_raise RuntimeError, "download failed", fn ->
        ZipDownload.send_chunked(stream, conn, "export.zip")
      end

      assert_called(
        Appsignal.send_error(:error, %RuntimeError{message: "download failed"}, :_, :_)
      )
    end
  end

  test "sends the stream as a zip attachment" do
    conn = ZipDownload.send_chunked(["zip bytes"], Plug.Test.conn(:get, "/"), "export.zip")

    assert conn.state == :chunked
    assert conn.status == 200
    assert ["application/zip" <> _] = Plug.Conn.get_resp_header(conn, "content-type")
  end
end
