defmodule Systems.Admin.UserModalView do
  @moduledoc """
  The dialog of a user on Admin → Users, opened from the row's menu button. It
  manages, one tab each (Account first):

  - Account: activate or deactivate the account; make a participant a creator.
  - Profiles (when the SaaS offers some, `Mica.SaaS.profiles/0`): each switched
    on or off.
  - Licenses (creators only): Publish and Pay-in, each switched on or off, with
    an end date picked from a period or a custom date. Saving goes through
    `License.Public.save/4`, which only system admins pass.

  Account and profile changes apply at once; licenses on Save. Every event
  checks that the current user is a system admin.
  """
  use MicaWeb, :modal_live_view

  alias Frameworks.Pixel
  alias Frameworks.Pixel.Text
  alias Systems.Account
  alias Systems.Admin
  alias Systems.License

  @modal_id "user-modal"

  def modal_id, do: @modal_id

  def get_model(:not_mounted_at_router, %{"user_id" => user_id}, _assigns) do
    Account.Public.get_user!(user_id)
  end

  @impl true
  def mount(:not_mounted_at_router, session, socket) do
    {
      :ok,
      assign(socket,
        locale: Map.get(session, "locale", :en),
        draft: %{},
        show_errors?: false,
        save_error: nil
      )
    }
  end

  @impl true
  def handle_event(event, params, %{assigns: %{current_user: user}} = socket) do
    if Admin.Public.admin?(user) do
      handle_admin_event(event, params, socket)
    else
      {:noreply, socket}
    end
  end

  defp handle_admin_event("select_tab", %{"tab" => tab}, socket) do
    tab = Enum.find([:account, :profiles, :licenses], :account, &(to_string(&1) == tab))
    {:noreply, socket |> assign(tab: tab) |> update_view_model()}
  end

  defp handle_admin_event("activate", _params, %{assigns: %{model: user}} = socket),
    do: update_user(socket, user, %{confirmed_at: NaiveDateTime.utc_now(:second)})

  defp handle_admin_event("deactivate", _params, %{assigns: %{model: user}} = socket),
    do: update_user(socket, user, %{confirmed_at: nil})

  defp handle_admin_event("make_creator", _params, %{assigns: %{model: user}} = socket),
    do: update_user(socket, user, %{creator: true})

  defp handle_admin_event(
         "toggle_profile",
         %{"profile" => name},
         %{assigns: %{model: user}} = socket
       ) do
    if Enum.any?(Mica.SaaS.profiles(), &(&1.name() == name)) do
      if Account.Public.has_profile?(user, name),
        do: Account.Public.remove_profile(user, name),
        else: Account.Public.add_profile(user, name)

      {:noreply, reload(socket)}
    else
      {:noreply, socket}
    end
  end

  defp handle_admin_event("toggle", %{"license" => license}, socket) do
    {:noreply, update_draft(socket, license, &Map.put(&1, :on?, not item(socket, license).on?))}
  end

  defp handle_admin_event("pick_period", %{"license" => license, "period" => period}, socket) do
    period =
      Enum.find([:keep | License.Public.periods()] ++ [:custom], &(to_string(&1) == period))

    {:noreply, update_draft(socket, license, &Map.put(&1, :period, period))}
  end

  defp handle_admin_event("custom_date", %{"license" => license, "custom_date" => date}, socket) do
    {:noreply, update_draft(socket, license, &Map.put(&1, :custom_date, date))}
  end

  defp handle_admin_event(
         "save",
         _params,
         %{assigns: %{vm: %{licenses: %{items: items}}}} = socket
       ) do
    if Enum.any?(items, &match?({:error, _}, &1.change)) do
      {:noreply, socket |> assign(show_errors?: true) |> update_view_model()}
    else
      save(socket, items)
    end
  end

  defp handle_admin_event(_event, _params, socket), do: {:noreply, socket}

  defp update_user(socket, user, attrs) do
    {:ok, _} = Account.Public.admin_update_user(user, attrs)
    {:noreply, reload(socket)}
  end

  defp reload(%{assigns: %{model: %Account.User{id: id}}} = socket) do
    socket |> assign(model: Account.Public.get_user!(id)) |> update_view_model()
  end

  defp save(%{assigns: %{current_user: by, model: user}} = socket, items) do
    changes =
      for %{id: license, change: change} <- items,
          change != :none,
          into: %{},
          do: {license, change}

    if changes == %{}, do: {:noreply, close(socket)}, else: save(socket, by, user, changes)
  end

  # Saved, the dialog shows the saved state, so a second Save before it closes
  # changes nothing.
  defp save(socket, by, user, changes) do
    case License.Public.save(by, user, changes) do
      :ok ->
        {:noreply, socket |> assign(draft: %{}) |> update_view_model() |> close()}

      {:error, reason} ->
        {:noreply,
         socket |> assign(show_errors?: true, save_error: reason) |> update_view_model()}
    end
  end

  defp close(socket), do: publish_event(socket, {:close_modal, %{modal_id: @modal_id}})

  defp item(%{assigns: %{vm: %{licenses: %{items: items}}}}, license),
    do: Enum.find(items, &(to_string(&1.id) == license))

  defp item(_socket, _license), do: nil

  defp update_draft(socket, license_string, fun) do
    case item(socket, license_string) do
      nil ->
        socket

      %{id: license} ->
        draft = Map.update(socket.assigns.draft, license, fun.(%{}), fun)
        socket |> assign(draft: draft) |> update_view_model()
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div id={modal_id()} data-testid="user-modal" class="flex flex-col gap-8">
      <div>
        <Text.title2 margin="mb-2"><%= @vm.title %></Text.title2>
        <Text.body_small color="text-grey2"><%= @vm.user_label %></Text.body_small>
      </div>

      <div role="tablist" class="flex flex-row w-fit h-10 rounded-full overflow-hidden bg-grey5" data-testid="user-tabs">
        <button
          :for={tab <- @vm.tabs}
          type="button"
          role="tab"
          id={"user-tab-#{tab.id}"}
          aria-selected={to_string(tab.active?)}
          aria-controls={if tab.active?, do: "user-tabpanel"}
          phx-click="select_tab"
          phx-value-tab={tab.id}
          class={["h-full px-4 text-button font-button", if(tab.active?, do: "bg-primary text-white", else: "bg-grey5 text-grey2")]}
          data-testid={"user-tab-#{tab.id}"}
        >
          <%= tab.title %>
        </button>
      </div>

      <div :if={@vm.tab == :account} id="user-tabpanel" role="tabpanel" aria-labelledby="user-tab-account" class="flex flex-col gap-4" data-testid="user-account">
        <Text.body_small testid="user-status"><%= @vm.account.status %></Text.body_small>
        <div class="flex flex-row gap-4">
          <Pixel.button
            :for={button <- @vm.account.buttons}
            variant={:secondary}
            phx-click={button.event}
            data-testid={"user-#{button.event}"}
          >
            <%= button.label %>
          </Pixel.button>
        </div>
      </div>

      <div :if={@vm.tab == :profiles} id="user-tabpanel" role="tabpanel" aria-labelledby="user-tab-profiles" class="flex flex-col gap-4" data-testid="user-profiles">
        <Text.body_small color="text-grey2"><%= @vm.profiles.note %></Text.body_small>
        <label
          :for={profile <- @vm.profiles.items}
          class="flex flex-row gap-3 items-center cursor-pointer w-fit"
        >
          <Pixel.checkbox
            checked={profile.on?}
            phx-click="toggle_profile"
            phx-value-profile={profile.id}
            data-testid={"profile-#{profile.id}-checkbox"}
          />
          <Text.title5 align="text-left"><%= profile.label %></Text.title5>
        </label>
      </div>

      <div :if={@vm.tab == :licenses} id="user-tabpanel" role="tabpanel" aria-labelledby="user-tab-licenses" class="flex flex-col gap-8" data-testid="user-licenses">
        <%= for item <- @vm.licenses.items do %>
          <.license_item item={item} />
        <% end %>

        <%= if @vm.licenses.error do %>
          <Pixel.message_bar tone={:warning} data-testid="licenses-error"><%= @vm.licenses.error %></Pixel.message_bar>
        <% end %>

        <div>
          <Pixel.button variant={:primary} phx-click="save" data-testid="licenses-save">
            <%= @vm.licenses.save_label %>
          </Pixel.button>
        </div>
      </div>
    </div>
    """
  end

  attr(:item, :map, required: true)

  defp license_item(assigns) do
    ~H"""
    <div class="flex flex-col gap-4" data-testid={"license-#{@item.id}"}>
      <label class="flex flex-row gap-3 items-center cursor-pointer w-fit">
        <Pixel.checkbox
          checked={@item.on?}
          phx-click="toggle"
          phx-value-license={@item.id}
          data-testid={"license-#{@item.id}-checkbox"}
        />
        <Text.title5 align="text-left"><%= @item.label %></Text.title5>
      </label>
      <div class="flex flex-col gap-1">
        <Text.body_small testid={"license-#{@item.id}-status"}><%= @item.status %></Text.body_small>
        <%= if @item.note do %>
          <Text.body_small color="text-grey2"><%= @item.note %></Text.body_small>
        <% end %>
      </div>

      <%= if @item.institutes do %>
        <%= if @item.institutes.warning do %>
          <div class="flex flex-col gap-2">
            <Pixel.message_bar tone={:warning} data-testid={"license-#{@item.id}-institute-warning"}>
              <%= @item.institutes.warning %>
            </Pixel.message_bar>
            <Text.body_small color="text-grey2"><%= @item.institutes.note %></Text.body_small>
          </div>
        <% else %>
          <Text.body_small testid={"license-#{@item.id}-institutes"}><%= @item.institutes.names %></Text.body_small>
        <% end %>
      <% end %>

      <%= if @item.periods do %>
        <form phx-change="pick_period" data-testid={"license-#{@item.id}-periods"}>
          <input type="hidden" name="license" value={@item.id} />
          <Pixel.field invalid={@item.error != nil}>
            <:label id={"license-#{@item.id}-periods-label"}><%= @item.periods.label %></:label>
            <Pixel.radio_group class="flex-col gap-4" aria-labelledby={"license-#{@item.id}-periods-label"}>
              <Pixel.radio
                :for={option <- @item.periods.options}
                name="period"
                value={option.id}
                checked={option.checked?}
                data-testid={"license-#{@item.id}-period-#{option.id}"}
              ><%= option.label %></Pixel.radio>
            </Pixel.radio_group>
            <:error_message :if={@item.error && not @item.custom?}><%= @item.error %></:error_message>
          </Pixel.field>
        </form>
      <% end %>

      <%= if @item.custom? do %>
        <form phx-change="custom_date" data-testid={"license-#{@item.id}-custom-form"}>
          <input type="hidden" name="license" value={@item.id} />
          <Pixel.field invalid={@item.error != nil}>
            <:label><%= @item.custom_label %></:label>
            <Pixel.text_field
              type="date"
              name="custom_date"
              value={@item.custom_date}
              min={@item.min_date}
              invalid={@item.error != nil}
              data-testid={"license-#{@item.id}-custom-date"}
            />
            <:error_message :if={@item.error}><%= @item.error %></:error_message>
          </Pixel.field>
        </form>
      <% end %>
    </div>
    """
  end
end
