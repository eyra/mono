defmodule Systems.Admin.LoginPage do
  use MicaWeb, :live_view_fabric

  on_mount({MicaWeb.Live.Hook.Base, __MODULE__})
  on_mount({MicaWeb.Live.Hook.User, __MODULE__})
  on_mount({MicaWeb.Live.Hook.Uri, __MODULE__})
  on_mount({Frameworks.GreenLight.LiveHook, __MODULE__})
  on_mount({Frameworks.Fabric.LiveHook, __MODULE__})

  import MicaWeb.Layouts.Stripped.Html
  import MicaWeb.Layouts.Stripped.Composer
  import MicaWeb.Menus

  import Ecto.Query
  alias Mica.Repo
  alias Systems.Account.User

  @impl true
  def mount(_params, _session, socket) do
    {
      :ok,
      socket
      |> assign(users: list_users(), active_menu_item: :admin)
      |> update_menus()
    }
  end

  def update_menus(%{assigns: %{current_user: user, uri: uri}} = socket) do
    menus = build_menus(stripped_menus_config(), user, uri)
    assign(socket, menus: menus)
  end

  # FIXME: Move this to Accounts
  defp list_users do
    from(u in User, where: is_nil(u.deleted_at), order_by: {:asc, :email})
    |> Repo.all()
  end

  # data(users, :any)
  @impl true
  def render(assigns) do
    ~H"""
    <.stripped menus={@menus}>
      <Area.page>
        <Margin.y id={:page_top} />
        <Area.form>
          <div class="text-title5 font-title5 sm:text-title3 sm:font-title3 lg:text-title2 lg:font-title2 mb-7 lg:mb-9">
            Log in
          </div>
          <div class="mb-6" />
          <a href="/auth/google?creator=true">
            <div class="pt-2px pb-2px active:pt-3px active:pb-1px active:shadow-top4px bg-grey1 rounded pl-4 pr-4">
              <div class="flex w-full justify-center items-center">
                <div>
                  <img class="mr-3 -mt-1" src={~m"/images/google.svg"} alt="">
                </div>
                <div class="h-11 focus:outline-none">
                  <div class="flex flex-col justify-center h-full items-center rounded">
                    <div class="text-white text-button font-button">
                      Sign in with Google account
                    </div>
                  </div>
                </div>
              </div>
            </div>
          </a>
        </Area.form>
      </Area.page>
    </.stripped>
    """
  end
end
