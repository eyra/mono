defmodule Systems.Fund.Form do
  use MicaWeb, :live_component_fabric

  require Logger

  import Frameworks.Pixel.Form
  alias Frameworks.Utility.EctoHelper
  alias Frameworks.Pixel.DropdownSelector
  alias Frameworks.Pixel.Text

  alias Systems.Fund

  # Initial update create
  @impl true
  def update(%{id: id, fund: nil, user: user, locale: locale}, socket) do
    title = dgettext("eyra-fund", "fund.create.title")
    fund = %Fund.Model{}
    changeset = Fund.Model.prepare(fund)

    {
      :ok,
      socket
      |> assign(
        id: id,
        title: title,
        user: user,
        locale: locale,
        fund: fund,
        changeset: changeset,
        validate_changeset?: false,
        currency_error: nil
      )
      |> update_currencies()
      |> update_options()
      |> update_selected_currency()
      |> compose_child(:currency_selector)
      |> init_buttons()
    }
  end

  # Initial update edit
  @impl true
  def update(%{id: id, fund: fund, user: user, locale: locale}, socket) do
    title = dgettext("eyra-fund", "fund.edit.title")
    changeset = Fund.Model.prepare(fund)

    {
      :ok,
      socket
      |> assign(
        id: id,
        title: title,
        user: user,
        locale: locale,
        fund: fund,
        changeset: changeset,
        validate_changeset?: true,
        currency_error: nil
      )
      |> init_buttons()
    }
  end

  @impl true
  def compose(:currency_selector, %{options: []}), do: nil

  def compose(:currency_selector, %{options: options, selected_currency: %{id: selected_id}}) do
    selected_option_index = Enum.find_index(options, &(&1.id == selected_id))

    %{
      module: DropdownSelector,
      params: %{
        options: options,
        selected_option_index: selected_option_index,
        background: :light,
        debounce: 0
      }
    }
  end

  defp update_selected_currency(%{assigns: %{currencies: [currency | _]}} = socket) do
    socket |> assign(selected_currency: currency)
  end

  defp update_selected_currency(socket) do
    socket |> assign(selected_currency: nil)
  end

  defp update_currencies(socket) do
    currencies =
      Fund.Public.list_bank_accounts(currency: Fund.CurrencyModel.preload_graph(:full))
      |> Enum.map(& &1.currency)

    socket |> assign(currencies: currencies)
  end

  defp update_options(%{assigns: %{currencies: currencies, locale: locale}} = socket) do
    options =
      Enum.map(currencies, fn currency ->
        %{
          id: currency.id,
          value: Fund.CurrencyModel.title(currency, locale)
        }
      end)

    socket |> assign(options: options)
  end

  defp init_buttons(%{assigns: %{myself: myself}} = socket) do
    socket
    |> assign(
      buttons: [
        %{
          action: %{type: :submit},
          face: %{type: :primary, label: dgettext("eyra-fund", "fund.submit.button")}
        },
        %{
          action: %{type: :send, event: "cancel", target: myself},
          face: %{type: :label, label: dgettext("eyra-ui", "cancel.button")}
        }
      ]
    )
  end

  @impl true
  def handle_event("change", %{"model" => attrs}, socket) do
    {
      :noreply,
      socket |> change(attrs)
    }
  end

  @impl true
  def handle_event("submit", %{"model" => attrs}, socket) do
    {:noreply, socket |> handle_submit(attrs)}
  end

  @impl true
  def handle_event("cancel", _, socket) do
    {:noreply, socket |> send_event(:parent, "fund_cancelled")}
  end

  @impl true
  def handle_event(
        "dropdown_selected",
        %{option: %{id: id}},
        %{assigns: %{currencies: currencies}} = socket
      ) do
    selected_currency = currencies |> Enum.find(&(&1.id == id))
    {:noreply, socket |> assign(selected_currency: selected_currency)}
  end

  @impl true
  def handle_event("dropdown_toggle", _payload, socket) do
    {:noreply, socket |> assign(currency_error: nil)}
  end

  defp change(
         %{assigns: %{fund: fund, validate_changeset?: validate_changeset?}} = socket,
         attrs
       ) do
    socket
    |> apply_change(
      fund
      |> Fund.Model.change(attrs)
      |> Fund.Model.validate(validate_changeset?)
    )
  end

  defp apply_change(socket, changeset) do
    case Ecto.Changeset.apply_action(changeset, :change) do
      {:ok, _fund} -> socket |> assign(changeset: changeset)
      {:error, changeset} -> socket |> assign(changeset: changeset)
    end
  end

  defp handle_submit(%{assigns: %{fund: %{currency: %{id: _id}} = fund}} = socket, attrs) do
    # Edit modus
    socket
    |> apply_submit(
      fund
      |> Fund.Model.change(attrs)
      |> Fund.Model.validate()
      |> Fund.Model.submit()
    )
  end

  defp handle_submit(%{assigns: %{selected_currency: nil}} = socket, _attrs) do
    socket
    |> assign(currency_error: dgettext("eyra-fund", "fund.currency.error.no_bank_account"))
  end

  defp handle_submit(
         %{assigns: %{fund: fund, user: user, selected_currency: selected_currency}} = socket,
         attrs
       ) do
    # Create modus
    socket
    |> apply_submit(
      fund
      |> Fund.Model.change(attrs)
      |> Fund.Model.validate()
      |> Fund.Model.submit(user, selected_currency)
    )
  end

  defp apply_submit(socket, changeset) do
    case EctoHelper.upsert(changeset) do
      {:ok, _fund} ->
        socket |> send_event(:parent, "fund_saved")

      {:error, changeset} ->
        socket |> assign(changeset: changeset)
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <Text.title3>
        <%= @title %>
      </Text.title3>
      <.spacing value="XS" />
      <.form id="fund_form" :let={form} for={@changeset} phx-change="change" phx-submit="submit" phx-target={@myself} >
        <.text_input form={form} field={:name} debounce="0" label_text={dgettext("eyra-fund", "fund.name.label")} />
        <.text_input form={form}
          field={:virtual_icon}
          maxlength="2"
          debounce="0"
          label_text={dgettext("eyra-fund", "fund.icon.label")}
        />

        <.child name={:currency_selector} fabric={@fabric}>
          <:header>
            <Text.form_field_label id={:currency_label}>
              <%= dgettext("eyra-fund", "fund.currency.label") %>
            </Text.form_field_label>
            <.spacing value="XXS" />
          </:header>
        </.child>

        <%= if @currency_error do %>
          <.spacing value="XS" />
          <div class="text-button font-button text-warning leading-6">
            <%= @currency_error %>
          </div>
        <% end %>

        <.spacing value="M" />
        <div class="flex flex-row gap-4">
          <%= for button <- @buttons do %>
            <Button.dynamic {button} />
          <% end %>
        </div>
      </.form>
    </div>
    """
  end
end
