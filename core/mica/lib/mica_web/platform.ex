defmodule MicaWeb.Platform do
  @moduledoc """
  The operating system class of a user agent, for logs: `:ios`, `:android`, `:desktop` or
  `:unknown`. The user agent itself is neither stored nor logged. A root LiveView that mounts
  `MicaWeb.Live.Hook.Platform` gets it as `@platform`.

  An iPad that asks for desktop sites sends a Mac user agent, so it counts as desktop.
  """

  @type t :: :ios | :android | :desktop | :unknown

  @spec classify(String.t() | nil) :: t()
  def classify(user_agent) when is_binary(user_agent) and user_agent != "" do
    cond do
      Browser.ios?(user_agent) -> :ios
      Browser.android?(user_agent) -> :android
      Browser.mobile?(user_agent) or Browser.tablet?(user_agent) -> :unknown
      true -> :desktop
    end
  end

  def classify(_user_agent), do: :unknown
end
