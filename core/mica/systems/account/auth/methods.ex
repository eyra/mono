defmodule Systems.Account.Auth.Methods do
  @moduledoc """
  The SaaS's sign-in methods, from `config :mica, :account, auth_methods:`, one entry per
  method:

      centerdata: %{satellite: true, provider: %{expose_sub: true}},
      google: %{satellite: true, provider: %{mx_provider: "google"}},
      email: %{satellite: true}

  - `satellite: true`: the method keeps a row per user (`satellite/1`); absent is false.
  - `provider`: the method is an identity provider, with its settings; absent means it isn't
    one. Settings:
    - `mx_provider`: the mail provider whose addresses sign in with it
      (`provider_for_mx_provider/1`);
    - `expose_sub: true`: the sub of this method is exposed to researchers as the
      participant's id, in the participants download and data storage (`expose_sub_methods/0`).
  """
  alias Frameworks.Utility

  @doc "The SaaS's sign-in methods and their settings; none when it configures none."
  def methods do
    Mica.Env.get(:account, [])
    |> Keyword.get(:auth_methods, %{})
  end

  def satellites do
    for {method, config} <- methods(), satellite?(config), into: %{} do
      {method, satellite_module(method)}
    end
  end

  def providers do
    for {method, config} <- methods(), provider(config), do: method
  end

  def satellite_providers do
    for {method, config} <- methods(), provider(config), satellite?(config), do: method
  end

  def provider?(method), do: methods() |> Map.get(method, %{}) |> provider() != nil

  def satellite(method), do: satellites() |> Map.fetch!(method)

  @doc """
  The sign-in methods with `provider: %{expose_sub: true}`: the sub of such a method is
  exposed to researchers as the participant's id (participants download and data storage).
  The `sub` in its satellite is the one place Next keeps it.
  """
  def expose_sub_methods do
    for {method, config} <- methods(),
        satellite?(config),
        provider(config)[:expose_sub] == true,
        do: method
  end

  @doc """
  The provider module of a sign-in method: `Systems.Account.Auth.Centerdata` for
  `:centerdata`, or the SaaS's own, found the same way as its satellite.
  """
  def provider_module(method) when is_atom(method) do
    Utility.Module.get("Account.Auth", method |> Atom.to_string() |> Macro.camelize())
  end

  defp satellite_module(method) do
    method = method |> Atom.to_string() |> Macro.camelize()
    Utility.Module.get("Account.Auth.#{method}", "UserModel")
  end

  def provider_for_mx_provider(nil), do: nil

  def provider_for_mx_provider(slug) do
    Enum.find_value(methods(), fn {method, config} ->
      satellite?(config) && provider(config)[:mx_provider] == slug && method
    end)
  end

  defp satellite?(config), do: Map.get(config, :satellite, false) == true

  # A provider's settings, `nil` for a method that isn't one. Settings in the old shape
  # (`provider: true`) are refused rather than read as none.
  defp provider(%{provider: %{} = settings}), do: settings
  defp provider(%{provider: other}), do: raise(ArgumentError, provider_error(other))
  defp provider(_config), do: nil

  defp provider_error(other),
    do: "auth_methods: `provider` is a map of the provider's settings, got: #{inspect(other)}"
end
