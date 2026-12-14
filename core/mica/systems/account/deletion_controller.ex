defmodule Systems.Account.DeletionController do
  @moduledoc """
  `DELETE /user/account`: the web side of account deletion (`Account.Deletion`), sent by
  the Profile tab once the user confirmed. Ends the session and goes to sign-in.
  """
  use MicaWeb, {:controller, [formats: [:html]]}

  alias Systems.Account

  def delete(%{assigns: %{current_user: user}} = conn, _params) do
    case Account.Public.delete_account(user) do
      {:ok, _deleted} ->
        conn
        |> put_flash(:info, dgettext("eyra-account", "delete.done"))
        |> Account.UserAuth.sign_out_current_user()
        |> redirect(to: Mica.SaaS.module().sign_in_page())

      {:error, :owner} ->
        conn
        |> put_flash(:error, dgettext("eyra-account", "delete.owner"))
        |> redirect(to: "/user/account")
    end
  end
end
