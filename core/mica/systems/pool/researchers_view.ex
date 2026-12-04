defmodule Systems.Pool.ResearchersView do
  @moduledoc """
  Embedded LiveView for the Researchers tab on the pool admin page: the pool's
  researcher list, with invite by exact email address and remove (after a
  confirmation) through `Account.PeopleEditorComponent`.

  `Pool.Public.add_researcher/3` and `remove_researcher/3` check on every change
  that the current user can manage the pool, and the add that the account is a
  researcher account.
  """
  use MicaWeb, :embedded_live_view

  alias Frameworks.Pixel.AlertBanner
  alias Frameworks.Pixel.Flash
  alias Systems.Account
  alias Systems.Pool

  def dependencies(), do: [:pool_id]

  def get_model(:not_mounted_at_router, _session, %{assigns: %{pool_id: pool_id}}) do
    Pool.Public.get!(pool_id)
  end

  @impl true
  def mount(:not_mounted_at_router, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def handle_view_model_updated(socket), do: socket

  @impl true
  def handle_info(
        {:add_user, %{user: user}},
        %{assigns: %{model: pool, current_user: me}} = socket
      ) do
    pool
    |> Pool.Public.add_researcher(user, me)
    |> handle_result(socket)
  end

  @impl true
  def handle_info(
        {:remove_user, %{user: user}},
        %{assigns: %{model: pool, current_user: me}} = socket
      ) do
    pool
    |> Pool.Public.remove_researcher(user, me)
    |> handle_result(socket)
  end

  defp handle_result(:ok, socket), do: {:noreply, update_view_model(socket)}

  defp handle_result(
         {:error, :participant_account},
         %{assigns: %{vm: %{participant_account_message: message}}} = socket
       ) do
    {:noreply, Flash.push_error(socket, message)}
  end

  defp handle_result({:error, :forbidden}, socket), do: {:noreply, socket}

  @impl true
  def render(assigns) do
    ~H"""
    <div data-testid="pool-researchers-view">
      <Area.content>
        <Margin.y id={:page_top} />

        <%= if @vm.empty_message do %>
          <div data-testid="pool-researchers-empty">
            <AlertBanner.alert type={:info} message={@vm.empty_message} />
          </div>
          <.spacing value="M" />
        <% end %>

        <.live_component
          module={Account.PeopleEditorComponent}
          id="researchers_editor"
          title={@vm.title}
          people={@vm.people}
          info={@vm.info}
          keep_last={false}
          show_match_profile={false}
          find_user={@vm.find_user}
          confirm_remove_text={@vm.confirm_remove_text}
          current_user={@current_user}
        />
      </Area.content>
    </div>
    """
  end
end
