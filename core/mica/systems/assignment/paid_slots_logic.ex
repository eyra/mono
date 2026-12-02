defmodule Systems.Assignment.PaidSlotsLogic do
  @moduledoc """
  Paid-slots concerns mixed into the parent LiveComponent (typically
  ParticipantsView):

    * `use` injects the LiveComponent callbacks
      (`compose(:pay_in_request_form, …)` and the paid-slots
      `handle_event/3` clauses) so the parent gets the modal lifecycle
      and payment-resume flow for free.
    * Public helpers (`assign_paid_slots_state/1`, `list_transactions/1`,
      `format_cents/1`, etc.) are called directly from the parent's
      `update/2` and render.

  Adding participants, resuming a payment and confirming a pay-in each ask
  `License.Public.check/4` for the signed-in user first; when it refuses,
  the block shows every reason (`pay_in_reasons`) and nothing goes ahead.

  All state lives on the parent component's socket; this module owns
  none.
  """

  use Gettext, backend: MicaWeb.Gettext
  use MicaWeb, :verified_routes

  alias Systems.Assignment
  alias Systems.Assignment.CurrencyHelpers
  alias Systems.Fund
  alias Systems.License

  defmacro __using__(_opts) do
    quote do
      require Logger
      import Systems.Assignment.PaidSlotsHtml

      @impl true
      def compose(:pay_in_request_form, %{
            assignment: assignment,
            user: user,
            pool: pool,
            active_currency: active_currency,
            transactions: transactions
          }) do
        %{
          module: Systems.Fund.PayInRequestForm,
          params: %{
            assignment: assignment,
            user: user,
            pool: pool,
            active_currency: active_currency,
            reward_locked?: transactions != []
          }
        }
      end

      @impl true
      def handle_event("add_budget", _, socket) do
        case Systems.Assignment.PaidSlotsLogic.check_pay_in(socket) do
          {:ok, _grounds} ->
            {:noreply,
             socket
             |> assign(pay_in_reasons: [])
             |> compose_child(:pay_in_request_form)
             |> show_modal(:pay_in_request_form, :compact)}

          {:error, reasons} ->
            {:noreply, assign(socket, pay_in_reasons: reasons)}
        end
      end

      @impl true
      def handle_event("pay_in_request_form_refused", %{reasons: reasons}, socket) do
        {:noreply,
         socket
         |> assign(pay_in_reasons: reasons)
         |> hide_modal(:pay_in_request_form)}
      end

      @impl true
      def handle_event("pay_in_request_form_hide", _, socket) do
        {:noreply, socket |> hide_modal(:pay_in_request_form)}
      end

      @impl true
      def handle_event("pay_in_request_form_cancelled", _, socket) do
        {:noreply, socket |> hide_modal(:pay_in_request_form)}
      end

      @impl true
      def handle_event("pay_in_request_form_submit", _, socket) do
        {:noreply,
         socket
         |> Systems.Assignment.PaidSlotsLogic.refresh_assignment()
         |> Systems.Assignment.PaidSlotsLogic.assign_transactions()
         |> hide_modal(:pay_in_request_form)}
      end

      @impl true
      def handle_event("pay_in_request_form_failed", _, socket) do
        {:noreply,
         socket
         |> Systems.Assignment.PaidSlotsLogic.refresh_assignment()
         |> Systems.Assignment.PaidSlotsLogic.assign_transactions()
         |> hide_modal(:pay_in_request_form)}
      end

      @impl true
      def handle_event("resume_payment", %{"provider-uid" => provider_uid}, socket) do
        case Systems.Assignment.PaidSlotsLogic.check_pay_in(socket) do
          {:ok, _grounds} ->
            resume_payment(assign(socket, pay_in_reasons: []), provider_uid)

          {:error, reasons} ->
            {:noreply, assign(socket, pay_in_reasons: reasons)}
        end
      end

      defp resume_payment(socket, provider_uid) do
        transactions = Map.get(socket.assigns, :transactions, [])

        if Enum.any?(transactions, &(&1.transaction_id == provider_uid)) do
          redirect_to_payment(socket, provider_uid)
        else
          Logger.warning(
            "[PaidSlots] Resume refused: #{inspect(provider_uid)} is not a transaction of this fund"
          )

          {:noreply,
           socket
           |> Frameworks.Pixel.Flash.push_error(
             dgettext("eyra-assignment", "panl_participants.resume.error")
           )}
        end
      end

      defp redirect_to_payment(socket, provider_uid) do
        case Systems.Payment.Public.get_transaction(provider_uid) do
          {:ok, %{payment_url: payment_url}} when is_binary(payment_url) ->
            {:noreply, redirect(socket, external: payment_url)}

          {:ok, _} ->
            Logger.warning("[PaidSlots] No payment_url for transaction #{provider_uid}")

            {:noreply,
             socket
             |> Frameworks.Pixel.Flash.push_error(
               dgettext("eyra-assignment", "panl_participants.resume.error")
             )}

          {:error, error} ->
            Logger.warning("[PaidSlots] Resume payment failed: #{inspect(error)}")

            {:noreply,
             socket
             |> Frameworks.Pixel.Flash.push_error(
               dgettext("eyra-assignment", "panl_participants.resume.error")
             )}
        end
      end
    end
  end

  def assign_paid_slots_state(%{assigns: %{content_flags: %{paid_slots: true}}} = socket) do
    socket
    |> assign_transactions()
    |> assign_active_currency()
    |> assign_add_button()
    |> Phoenix.Component.assign_new(:pay_in_reasons, fn -> [] end)
  end

  def assign_paid_slots_state(socket), do: socket

  @doc "Whether the signed-in user, who acts, may pay in for this study now."
  def check_pay_in(%{assigns: %{user: user, pool: pool}}) do
    License.Public.check(user, :pay_in, %{pool: pool})
  end

  def reason_text(reason), do: License.Reason.text(reason)

  def helpdesk_button do
    %{
      action: %{type: :redirect, to: ~m"/support/helpdesk"},
      face: %{
        type: :plain,
        icon: :forward,
        label: dgettext("eyra-nextaction", "license.helpdesk.cta")
      },
      testid: "pay-in-helpdesk-button"
    }
  end

  def assign_transactions(%{assigns: %{assignment: assignment}} = socket) do
    Phoenix.Component.assign(socket, transactions: list_transactions(assignment))
  end

  def assign_active_currency(%{assigns: %{assignment: assignment}} = socket) do
    Phoenix.Component.assign(socket, active_currency: active_currency(assignment))
  end

  def assign_add_button(%{assigns: %{myself: myself}} = socket) do
    button = %{
      action: %{type: :send, event: "add_budget", target: myself},
      face: %{
        type: :primary,
        label: dgettext("eyra-assignment", "panl_participants.add.button")
      },
      testid: "pay-add-participants-button"
    }

    Phoenix.Component.assign(socket, add_button: button)
  end

  def refresh_assignment(%{assigns: %{assignment: %{id: id}}} = socket) do
    assignment = Assignment.Public.get!(id, Assignment.Model.preload_graph(:down))
    Phoenix.Component.assign(socket, assignment: assignment, entity: assignment.info)
  end

  def list_transactions(%{fund: nil}), do: []

  def list_transactions(%{fund: fund}) do
    Fund.Public.list_transactions_by_fund(fund)
  end

  def active_currency(%{fund: %{currency_ledger: %{currency: currency}}}), do: currency
  def active_currency(_), do: :EUR

  def format_cents(value), do: CurrencyHelpers.format_cents(value)

  def budget_description(subject_count, subject_reward) do
    dgettext("eyra-assignment", "payment.budget.description",
      count: subject_count || 0,
      reward: format_cents(subject_reward)
    )
  end

  def status_tag(:completed) do
    %{
      text: dgettext("eyra-assignment", "payment.status.paid"),
      bg_color: "bg-success",
      text_color: "text-success"
    }
  end

  def status_tag(:pending) do
    %{
      text: dgettext("eyra-assignment", "payment.status.pending"),
      bg_color: "bg-warning",
      text_color: "text-warning"
    }
  end

  def status_tag(:failed) do
    %{
      text: dgettext("eyra-assignment", "payment.status.failed"),
      bg_color: "bg-deletelight",
      text_color: "text-delete"
    }
  end
end
