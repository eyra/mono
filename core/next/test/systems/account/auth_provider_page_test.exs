defmodule Next.Systems.Account.AuthProviderPageTest do
  use NextWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  setup do
    original_providers =
      Application.get_env(:mica, :account, []) |> Keyword.get(:auth_methods, %{})

    on_exit(fn ->
      account = Application.get_env(:mica, :account, [])

      Application.put_env(
        :mica,
        :account,
        Keyword.put(account, :auth_methods, original_providers)
      )
    end)

    :ok
  end

  defp set_providers(providers) do
    satellites =
      Map.new(providers, fn
        :surfconext -> {:surfconext, %{provider: true, satellite: true}}
        :google -> {:google, %{provider: true, satellite: true}}
        :mock -> {:mock, %{provider: true, satellite: false}}
      end)

    account = Application.get_env(:mica, :account, [])
    Application.put_env(:mica, :account, Keyword.put(account, :auth_methods, satellites))
  end

  describe "rendering" do
    test "renders welcome and Sign in with [provider] button for known provider", %{conn: conn} do
      set_providers([:surfconext])
      {:ok, _view, html} = live(conn, "/user/auth/surfconext")

      assert html =~ "Welcome"
      assert html =~ "Surfconext"
      assert html =~ "/auth/surfconext"
      assert html =~ "/images/logos/platforms/surfconext.svg"
    end

    test "derives name, logo, and auth_path from the provider key", %{conn: conn} do
      set_providers([:mock])
      {:ok, _view, html} = live(conn, "/user/auth/mock")

      assert html =~ "Mock"
      assert html =~ "/auth/mock"
      assert html =~ "/images/logos/platforms/mock.svg"
    end

    test "every sign-in provider of the SaaS has the logo the page shows" do
      for {provider, %{provider: true}} <- Application.get_env(:mica, :account)[:auth_methods] do
        path = Application.app_dir(:mica, "priv/static/images/logos/platforms/#{provider}.svg")
        assert File.exists?(path), "no logo for #{provider}"
      end
    end
  end

  describe "unknown provider" do
    test "redirects to signin when provider not in auth_providers", %{conn: conn} do
      set_providers([:surfconext])

      assert {:error, {:redirect, %{to: "/user/signin"}}} =
               live(conn, "/user/auth/unknown")
    end

    test "redirects to signin when auth_providers is empty", %{conn: conn} do
      set_providers([])

      assert {:error, {:redirect, %{to: "/user/signin"}}} =
               live(conn, "/user/auth/surfconext")
    end
  end
end
