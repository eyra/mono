defmodule Systems.Content.PageBuilder do
  @callback set_status(socket :: Phoenix.LiveView.Socket.t(), status :: atom()) ::
              Phoenix.LiveView.Socket.t()

  defmacro __using__(_) do
    quote do
      @behaviour Systems.Content.PageBuilder

      @doc """
      Puts the content online when `License.Public.check/4` lets the signed-in
      user, who acts, do `action` on `target`; otherwise shows every reason.
      Each page builder names its action.
      """
      def handle_publish(%{assigns: %{current_user: user}} = socket, action, target \\ %{}) do
        case Systems.License.Public.check(user, action, target) do
          {:ok, _grounds} -> set_status(socket, :online)
          {:error, reasons} -> Systems.License.RefusalView.show(socket, action, target, reasons)
        end
      end

      def handle_retract(socket) do
        socket |> set_status(:offline)
      end

      def handle_close(socket) do
        socket |> set_status(:idle)
      end

      def handle_open(socket) do
        socket |> set_status(:concept)
      end
    end
  end
end
