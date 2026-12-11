defmodule Systems.Account.IdentityProviderSelectorTest do
  # The tests configure the sign-in methods
  use Mica.DataCase, async: false

  alias Frameworks.Audience
  alias Systems.Account

  setup do
    account = Application.get_env(:mica, :account)

    on_exit(fn ->
      if account,
        do: Application.put_env(:mica, :account, account),
        else: Application.delete_env(:mica, :account)
    end)

    Application.put_env(:mica, :account,
      auth_methods: %{
        centerdata: %{provider: true, satellite: true},
        mock: %{provider: true, satellite: false}
      }
    )

    %{user: Factories.insert!(:creator)}
  end

  defp signed_in_with_centerdata(user) do
    Repo.insert!(%Account.Auth.Centerdata.UserModel{user: user, sub: "sub-#{user.id}"})
    user
  end

  defp identity_provider(method), do: Audience.new(identity_provider: method)

  test "Account offers it as identity_provider" do
    assert Mica.SaaS.audience_selectors()[:identity_provider] ==
             Account.IdentityProviderSelector
  end

  test "allows a user linked to the sign-in method", %{user: user} do
    assert Audience.allows?(identity_provider(:centerdata), signed_in_with_centerdata(user))
  end

  test "doesn't allow a user who never signed in with it", %{user: user} do
    _other = signed_in_with_centerdata(Factories.insert!(:creator))

    refute Audience.allows?(identity_provider(:centerdata), user)
  end

  test "a method without a satellite, or one that isn't configured, allows no one",
       %{user: user} do
    user = signed_in_with_centerdata(user)

    refute Audience.allows?(identity_provider(:mock), user)
    refute Audience.allows?(identity_provider(:surfconext), user)
  end

  test "a string method lets no one in", %{user: user} do
    refute Audience.allows?(identity_provider("centerdata"), signed_in_with_centerdata(user))
  end
end
