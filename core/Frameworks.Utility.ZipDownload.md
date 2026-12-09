# `Frameworks.Utility.ZipDownload`
[🔗](https://github.com/eyra/mono/blob/main/mica/frameworks/utility/zip_download.ex#L1)

Sends a Packmatic zip stream as a chunked download, like
`Packmatic.Conn.send_chunked/3`, and reports an error while streaming to
AppSignal before re-raising it.

AppSignal's Phoenix integration closes the request's span when the response
starts, so it has nothing to add a later error to, and AppSignal's error
backend skips crashed cowboy request processes. Without this, a download that
fails halfway is only a log line.

# `send_chunked`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
