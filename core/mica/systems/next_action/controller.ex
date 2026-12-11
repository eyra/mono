defmodule Systems.NextAction.Controller do
  @moduledoc """
  The button of a next action (`NextAction.Public.open_action/1`) leads here.
  A click POSTs, with the page's CSRF token: the next action is cleared, then
  the user goes where its button leads. A GET (the button opened in a new tab)
  only goes there and clears nothing. Where that is comes from the stored next
  action. Once it is gone, such as on a second click, the button's own path
  (`to`) leads on when it is a path on this site; otherwise the To-do page.
  """
  use MicaWeb,
      {:controller, [formats: [:html], layouts: [html: MicaWeb.Layouts], namespace: MicaWeb]}

  alias Systems.NextAction

  def open(%{assigns: %{current_user: user}} = conn, params),
    do: redirect_to(conn, params, &NextAction.Public.open_next_action(user, &1, &2))

  def show(%{assigns: %{current_user: user}} = conn, params),
    do: redirect_to(conn, params, &NextAction.Public.next_action_target(user, &1, &2))

  defp redirect_to(conn, params, target) do
    with %{"action" => action} when is_binary(action) <- params,
         {:ok, key} <- key(params),
         {:ok, to} <- target.(action, key) do
      redirect(conn, to: to)
    else
      _ -> redirect(conn, to: fallback(params))
    end
  end

  defp key(%{"key" => key}) when is_binary(key), do: {:ok, key}
  defp key(%{"key" => _key}), do: :error
  defp key(_params), do: {:ok, nil}

  defp fallback(%{"to" => to}) when is_binary(to) do
    if Phoenix.URL.classify_local_path(to) == :ok, do: to, else: ~m"/todo"
  end

  defp fallback(_params), do: ~m"/todo"
end
