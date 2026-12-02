defmodule Frameworks.Utility.ZipDownload do
  @moduledoc """
  Sends a Packmatic zip stream as a chunked download, like
  `Packmatic.Conn.send_chunked/3`, and reports an error while streaming to
  AppSignal before re-raising it.

  AppSignal's Phoenix integration closes the request's span when the response
  starts, so it has nothing to add a later error to, and AppSignal's error
  backend skips crashed cowboy request processes. Without this, a download that
  fails halfway is only a log line.
  """

  def send_chunked(stream, conn, filename) do
    Packmatic.Conn.send_chunked(stream, conn, filename)
  catch
    kind, reason ->
      Appsignal.send_error(
        kind,
        reason,
        __STACKTRACE__,
        &Appsignal.Span.set_name(&1, Appsignal.Metadata.name(conn))
      )

      :erlang.raise(kind, reason, __STACKTRACE__)
  end
end
