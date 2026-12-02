defmodule Systems.Content.PageBuilder do
  alias Systems.Content

  @callback set_status(socket :: Phoenix.LiveView.Socket.t(), status :: atom()) ::
              Phoenix.LiveView.Socket.t()

  @doc "Shows the dialog that lists every reason publishing was refused, each with who can help."
  def handle_publish_blocked(%{assigns: %{fabric: fabric}} = socket, reasons) do
    child =
      Fabric.prepare_child(fabric, :publish_blocked_view, Content.PublishBlockedView, %{
        reasons: reasons
      })

    socket
    |> Fabric.add_child(child)
    |> Fabric.ModalController.show_modal(:publish_blocked_view, :compact)
  end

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
          {:error, reasons} -> Content.PageBuilder.handle_publish_blocked(socket, reasons)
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
