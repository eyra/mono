defmodule Systems.NextAction.Controller do
  @moduledoc """
  The button of a next action (`NextAction.Public.to_view_model/1`) leads
  here. A click POSTs, with the page's CSRF token: the next action is cleared,
  then the user goes where its button leads. A GET (the button opened in a new
  tab) only goes there and clears nothing. Where that is comes from the stored
  next action, never from the request.
  """
  use MicaWeb,
      {:controller, [formats: [:html], layouts: [html: MicaWeb.Layouts], namespace: MicaWeb]}

  alias Systems.NextAction

  def open(%{assigns: %{current_user: user}} = conn, params),
    do: redirect_to(conn, params, &NextAction.Public.open_next_action(user, &1, &2))

  def show(%{assigns: %{current_user: user}} = conn, params),
    do: redirect_to(conn, params, &NextAction.Public.next_action_target(user, &1, &2))

  defp redirect_to(conn, %{"action" => action} = params, target) when is_binary(action) do
    with {:ok, key} <- key(params),
         {:ok, to} <- target.(action, key) do
      redirect(conn, to: to)
    else
      _ -> redirect(conn, to: ~m"/todo")
    end
  end

  defp redirect_to(conn, _params, _target), do: redirect(conn, to: ~m"/todo")

  defp key(%{"key" => key}) when is_binary(key), do: {:ok, key}
  defp key(%{"key" => _key}), do: :error
  defp key(_params), do: {:ok, nil}
end
