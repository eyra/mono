defmodule Next.ReferenceSurveyHost.Router do
  @moduledoc false
  use Plug.Router, copy_opts_to_assign: :options

  alias Next.ReferenceSurveyHost
  alias Next.ReferenceSurveyHost.Page
  alias Next.ReferenceSurveyHost.Questionnaire
  alias Next.ReferenceSurveyHost.SignIn

  plug(Plug.Parsers, parsers: [:urlencoded], pass: ["*/*"])
  plug(:put_host)
  plug(:match)
  plug(:dispatch)

  get("/.well-known/openid-configuration", do: SignIn.configuration(conn, host(conn)))
  get("/.well-known/jwks.json", do: Page.json(conn, 200, ReferenceSurveyHost.key_set(host(conn))))
  get("/authorize", do: SignIn.authorize(conn, host(conn)))
  post("/authorize", do: SignIn.sign_in(conn, host(conn)))
  post("/token", do: SignIn.token(conn, host(conn)))
  get("/launch", do: Questionnaire.launch(conn, host(conn)))
  get("/questionnaire/:id", do: Questionnaire.show(conn, host(conn), id))
  post("/questionnaire/:id", do: Questionnaire.answer(conn, host(conn), id))
  match(_, do: Page.error(conn, 404, "Not found"))

  defp put_host(%{assigns: %{options: [table: table]}} = conn, _opts),
    do: assign(conn, :host, ReferenceSurveyHost.get(table))

  defp host(%{assigns: %{host: host}}), do: host
end

defmodule Next.ReferenceSurveyHost.Page do
  @moduledoc false
  import Plug.Conn

  def html(conn, status, title, body) do
    conn
    |> put_resp_content_type("text/html")
    |> put_resp_header("cache-control", "no-store")
    |> put_resp_header("referrer-policy", "no-referrer")
    |> send_resp(status, """
    <!DOCTYPE html>
    <html lang="en">
    <head><meta charset="utf-8"><title>#{escape(title)} · Reference survey host</title></head>
    <body style="font-family: sans-serif; max-width: 36rem; margin: 2rem auto;">
    <h1>#{escape(title)}</h1>
    #{body}
    </body>
    </html>
    """)
  end

  def error(conn, status, message) do
    html(
      conn,
      status,
      "Something went wrong",
      ~s(<p data-testid="host-error">#{escape(message)}</p>)
    )
  end

  def json(conn, status, data) do
    conn
    |> put_resp_content_type("application/json")
    |> put_resp_header("cache-control", "no-store")
    |> send_resp(status, Jason.encode!(data))
  end

  def redirect(conn, url) do
    conn
    |> put_resp_header("location", url)
    |> put_resp_header("referrer-policy", "no-referrer")
    |> send_resp(303, "")
  end

  def escape(text), do: text |> to_string() |> Plug.HTML.html_escape()
end
