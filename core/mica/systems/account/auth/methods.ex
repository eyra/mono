defmodule Systems.Account.Auth.Methods do
  alias Frameworks.Utility

  def methods do
    Mica.Env.fetch!(:account)
    |> Keyword.fetch!(:auth_methods)
  end

  def satellites do
    methods()
    |> Enum.filter(fn {_method, config} -> config.satellite end)
    |> Map.new(fn {method, _config} -> {method, satellite_module(method)} end)
  end

  def providers do
    methods()
    |> Enum.filter(fn {_method, config} -> config.provider end)
    |> Enum.map(fn {method, _config} -> method end)
  end

  def satellite_providers do
    methods()
    |> Enum.filter(fn {_method, config} -> config.provider && config.satellite end)
    |> Enum.map(fn {method, _config} -> method end)
  end

  def provider?(method), do: methods() |> Map.get(method, %{}) |> Map.get(:provider, false)

  def satellite(method), do: satellites() |> Map.fetch!(method)

  @doc """
  The sign-in methods of panels: a provider with a satellite whose `panel?/0` is true, such
  as `:centerdata`. Their satellite is the one place a member's `sub` lives. None for a
  SaaS that configures no sign-in methods.
  """
  def panel_methods do
    if Mica.Env.get(:account),
      do: Enum.filter(satellite_providers(), &panel?/1),
      else: []
  end

  defp panel?(method) do
    provider = provider_module(method)

    Code.ensure_loaded?(provider) and function_exported?(provider, :panel?, 0) and
      provider.panel?()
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
    methods()
    |> Enum.find_value(fn {method, config} ->
      config.provider && config.satellite && config[:mx_provider] == slug && method
    end)
  end
end
