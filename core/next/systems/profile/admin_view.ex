defmodule Next.Systems.Profile.AdminView do
  @moduledoc """
  The Profiles tab on the Admin page: find an account by its email address, then switch
  each of its profiles on or off (`Profile.Public.put/3`). A profile decides what the
  app's Home shows the account.

  Only system admins see the tab's content (`@vm.allowed?`); every event checks it again.
  """
  use NextWeb, :embedded_live_view

  alias Frameworks.Pixel
  alias Frameworks.Pixel.Button
  alias Frameworks.Pixel.Text
  alias Next.Systems.Profile
  alias Systems.Account
  alias Systems.Admin
  alias Systems.Observatory

  def dependencies(), do: [:current_user]

  def get_model(:not_mounted_at_router, _session, _assigns) do
    Observatory.SingletonModel.instance()
  end

  @impl true
  def mount(:not_mounted_at_router, _session, socket) do
    {:ok, assign(socket, email: "", found: nil)}
  end

  @impl true
  def handle_event(event, params, %{assigns: %{current_user: user}} = socket) do
    if Admin.Public.admin?(user) do
      handle_allowed_event(event, params, socket)
    else
      {:noreply, socket}
    end
  end

  defp handle_allowed_event("find", %{"email" => email}, socket) do
    email = String.trim(email)
    found = Account.Public.get_user_by_email(email) || :not_found
    {:noreply, socket |> assign(email: email, found: found) |> update_view_model()}
  end

  defp handle_allowed_event(
         "toggle",
         %{"profile" => name},
         %{assigns: %{found: %Account.User{id: id}}} = socket
       ) do
    user = Account.Public.get_user!(id)
    Profile.Public.put(user, name, not Account.Public.has_profile?(user, name))

    {:noreply, socket |> assign(found: Account.Public.get_user!(id)) |> update_view_model()}
  end

  defp handle_allowed_event(_event, _params, socket), do: {:noreply, socket}

  @impl true
  def render(%{vm: %{allowed?: false}} = assigns) do
    ~H"""
    <div data-testid="profile-admin-view"></div>
    """
  end

  def render(assigns) do
    ~H"""
    <div data-testid="profile-admin-view">
      <Area.page>
        <Margin.y id={:page_top} />
        <Text.title2><%= @vm.title %></Text.title2>
        <Text.body_large><%= @vm.intro %></Text.body_large>
        <.spacing value="M" />

        <form phx-submit="find" class="flex flex-row items-end gap-4" data-testid="profile-find-form">
          <div class="flex-grow max-w-form">
            <Pixel.field>
              <:label><%= @vm.email_label %></:label>
              <Pixel.text_field
                type="email"
                name="email"
                value={@vm.email}
                data-testid="profile-email"
              />
            </Pixel.field>
          </div>
          <Button.dynamic {@vm.find_button} testid="profile-find-button" />
        </form>
        <.spacing value="M" />

        <.result :if={@vm.result} result={@vm.result} />
      </Area.page>
    </div>
    """
  end

  attr(:result, :map, required: true)

  defp result(%{result: %{not_found: _}} = assigns) do
    ~H"""
    <Text.body_large testid="profile-not-found"><%= @result.not_found %></Text.body_large>
    """
  end

  defp result(assigns) do
    ~H"""
    <div class="flex flex-col gap-4" data-testid="profile-result">
      <Text.body_small color="text-grey2"><%= @result.user_label %></Text.body_small>
      <label
        :for={item <- @result.items}
        class="flex flex-row gap-3 items-center cursor-pointer w-fit"
      >
        <Pixel.checkbox
          checked={item.on?}
          phx-click="toggle"
          phx-value-profile={item.id}
          data-testid={"profile-#{item.id}-checkbox"}
        />
        <Text.title5 align="text-left"><%= item.label %></Text.title5>
      </label>
    </div>
    """
  end
end
