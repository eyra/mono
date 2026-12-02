defmodule Systems.Alliance.Routes do
  defmacro routes() do
    quote do
      scope "/", Systems.Alliance do
        pipe_through([:browser, :require_authenticated_member])
        live("/alliance/:id/callback", CallbackPage)
        get("/alliance/launch/:tool_id", LaunchController, :launch)
      end

      # The result token authenticates the return and the webhook, not a session.
      scope "/", Systems.Alliance do
        pipe_through([:browser])
        get("/alliance/return", ResultController, :return)
      end

      # No pipeline: a host may send any Accept header, such as application/jwt
      scope "/", Systems.Alliance do
        post("/api/alliance/results", ResultController, :create)
      end
    end
  end
end
