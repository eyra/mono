defmodule Systems.Account.Auth.MethodsTest do
  use ExUnit.Case, async: false

  alias Systems.Account.Auth.Methods

  setup do
    # Mica's own suite configures no SaaS, so no account config.
    account = Application.get_env(:mica, :account)

    Application.put_env(
      :mica,
      :account,
      Keyword.put(account || [], :auth_methods, %{
        surfconext: %{satellite: true, provider: %{}},
        centerdata: %{satellite: true, provider: %{expose_sub: true}},
        google: %{satellite: true, provider: %{mx_provider: "google"}},
        email: %{satellite: true},
        mock: %{provider: %{}}
      })
    )

    on_exit(fn ->
      if account,
        do: Application.put_env(:mica, :account, account),
        else: Application.delete_env(:mica, :account)
    end)

    :ok
  end

  test "derives satellite modules" do
    assert Methods.satellites() == %{
             surfconext: Systems.Account.Auth.Surfconext.UserModel,
             centerdata: Systems.Account.Auth.Centerdata.UserModel,
             google: Systems.Account.Auth.Google.UserModel,
             email: Systems.Account.Auth.Email.UserModel
           }
  end

  test "returns providers and satellite-backed providers" do
    assert Enum.sort(Methods.providers()) == [:centerdata, :google, :mock, :surfconext]
    assert Enum.sort(Methods.satellite_providers()) == [:centerdata, :google, :surfconext]
  end

  test "returns a satellite module" do
    assert Methods.satellite(:google) == Systems.Account.Auth.Google.UserModel
  end

  test "exposes the sub of the providers with a satellite that say so, read from the config" do
    assert Methods.expose_sub_methods() == [:centerdata]

    put_methods(%{
      centerdata: %{satellite: true, provider: %{}},
      google: %{satellite: true, provider: %{expose_sub: true}},
      mock: %{provider: %{expose_sub: true}}
    })

    assert Methods.expose_sub_methods() == [:google]
  end

  test "a method without a provider key is not a provider" do
    refute Methods.provider?(:email)
    assert Methods.provider?(:mock)
    refute :email in Methods.providers()
    refute :email in Methods.satellite_providers()
  end

  test "refuses provider settings in the old shape" do
    put_methods(%{google: %{satellite: true, provider: true}})

    assert_raise ArgumentError, ~r/`provider` is a map/, fn -> Methods.providers() end
  end

  test "has no methods when the SaaS configures none" do
    Application.delete_env(:mica, :account)

    assert Methods.methods() == %{}
    assert Methods.expose_sub_methods() == []
  end

  test "routes supported MX providers" do
    assert Methods.provider_for_mx_provider("google") == :google
    assert Methods.provider_for_mx_provider("microsoft") == nil
    assert Methods.provider_for_mx_provider(nil) == nil
  end

  defp put_methods(auth_methods),
    do: Application.put_env(:mica, :account, auth_methods: auth_methods)
end
