defmodule Systems.Home.PageBuilder do
  use MicaWeb, :verified_routes
  use Mica.FeatureFlags

  use Gettext, backend: MicaWeb.Gettext
  import Frameworks.Utility.List

  alias MicaWeb.UI.Timestamp
  alias Frameworks.Utility.ViewModelBuilder
  alias Systems.Home

  alias Systems.Account
  alias Systems.Assignment
  alias Systems.Advert
  alias Systems.Fund
  alias Systems.NextAction
  alias Systems.Pool
  alias Systems.Crew

  # Number of studies shown on the home page before linking to the marketplace
  @home_card_limit 3

  @payout_currency "euro"

  # For guest users
  def view_model(_, %{current_user: nil}) do
    %{
      hero: %{
        type: :landing_page,
        params: %{
          title: dgettext("eyra-home", "guest.title"),
          caption: dgettext("eyra-home", "guest.caption")
        }
      },
      active_menu_item: :home,
      next_best_action: nil,
      view_type: :guest,
      sign_up_url: Mica.SaaS.module().sign_up_page(:creator, nil) || ~m"/user/signup/creator",
      include_right_sidepadding?: false
    }
  end

  # For logged in users
  def view_model(_, %{current_user: user} = assigns) do
    %{
      hero: %{
        type: :landing_page,
        params: %{
          title: dgettext("eyra-home", "member.title")
        }
      },
      active_menu_item: :home,
      next_best_action: NextAction.Public.next_best_action(user),
      view_type: :logged_in,
      blocks: blocks(user, assigns),
      include_right_sidepadding?: false
    }
  end

  @doc """
  The blocks of the home of a signed-in user, in order, behind the home's feature
  flags. The web home and the BFF's home page (`Systems.Home.BFFPage`) both show these.
  """
  def block_keys(%Account.User{} = user) do
    [:next_best_action]
    |> append_if(:rewards_summary, feature_enabled?(:panl_post_launch))
    |> append_if(
      :panl_marketplace,
      feature_enabled?(:panl_post_launch) and Pool.Public.participant?(:panl, user)
    )
    |> append_if(:participated, feature_enabled?(:panl_post_launch))
  end

  @doc """
  The user's reward totals per status with their `payout_status`, or nil when there
  are no rewards and no unresolved payout.
  """
  def rewards_summary(%Account.User{} = user) do
    case {Fund.Public.summarize_rewards(user, @payout_currency), Fund.Public.payout_status(user)} do
      {%{
         pending_cents: 0,
         approved_cents: 0,
         rejected_cents: 0,
         donating_cents: 0,
         donated_cents: 0
       }, :none} ->
        nil

      {totals, payout_status} ->
        Map.put(totals, :payout_status, payout_status)
    end
  end

  @doc "The assignments the user took part in, as content items."
  def participated(%Account.User{} = user) do
    Assignment.Public.list_by_participant(user, Assignment.Model.preload_graph(:down))
    |> Enum.map(&to_content_item(&1, user))
  end

  @doc """
  The Panl marketplace: up to #{@home_card_limit} cards of the studies open to the
  user, the count of all of them and the path to the whole marketplace.
  """
  def panl_marketplace(%Account.User{} = user, assigns) do
    %Pool.Model{id: panl_id} = panl = Pool.Public.get_panl()

    adverts =
      Advert.Public.list_by_pool_and_status(panl, :online,
        preload: Advert.Model.preload_graph(:down)
      )
      |> Enum.filter(&(Advert.Public.validate_open(&1, user) == :ok))

    %{
      title: dgettext("eyra-pool", "marketplace.title"),
      cards: adverts |> Enum.take(@home_card_limit) |> Enum.map(&to_card(&1, assigns)),
      count: Enum.count(adverts),
      more_path: ~m"/pool/#{panl_id}/marketplace",
      pool_slug: Pool.Model.slug(panl)
    }
  end

  defp blocks(user, assigns) do
    block_keys(user)
    |> Enum.map(&{&1, block(&1, user, assigns)})
    |> Enum.reject(fn {_, map} -> map == nil end)
  end

  defp block(:rewards_summary, %Account.User{} = user, _assigns) do
    case rewards_summary(user) do
      nil ->
        nil

      %{approved_cents: approved_cents} = summary ->
        %{
          module: Home.RewardsSummaryView,
          params:
            summary
            |> Map.put(:labels, rewards_summary_labels(approved_cents))
            |> Map.put(:user, user)
            |> Map.put(:payout_currency, @payout_currency)
            |> Map.put(:donate_enabled?, feature_enabled?(:opp_phase_3))
        }
    end
  end

  defp block(:next_best_action, %Account.User{} = user, _assigns) do
    if next_best_action = NextAction.Public.next_best_action(user) do
      %{
        module: Home.NextBestActionView,
        params: %{
          next_best_action: next_best_action
        }
      }
    else
      nil
    end
  end

  defp block(:participated, %Account.User{} = user, _assigns) do
    case participated(user) do
      [] ->
        nil

      content_items ->
        %{
          module: Home.ParticipatedView,
          params: %{
            content_items: content_items,
            labels: participated_labels()
          }
        }
    end
  end

  defp block(:panl_marketplace, %Account.User{} = user, assigns) do
    %{module: Home.AdvertsView, params: panl_marketplace(user, assigns)}
  end

  def rewards_summary_labels(approved_cents) do
    threshold = Assignment.CurrencyHelpers.format_cents(Fund.Public.payout_threshold_cents())

    %{
      title: dgettext("eyra-fund", "rewards_summary.title"),
      pending_pill: dgettext("eyra-fund", "rewards_summary.pending.pill"),
      pending_caption: dgettext("eyra-fund", "rewards_summary.pending.caption"),
      approved_pill: dgettext("eyra-fund", "rewards_summary.approved.pill"),
      approved_caption:
        dgettext("eyra-fund", "rewards_summary.approved.threshold", amount: threshold),
      rejected_pill: dgettext("eyra-fund", "rewards_summary.rejected.pill"),
      payout_button: dgettext("eyra-fund", "rewards_summary.payout.button"),
      payout_below_threshold:
        dgettext("eyra-fund", "rewards_summary.payout.below_threshold", amount: threshold),
      payout_handoff_title: dgettext("eyra-fund", "rewards_summary.payout.handoff.title"),
      payout_handoff_body:
        dgettext("eyra-fund", "rewards_summary.payout.handoff.body",
          amount: Assignment.CurrencyHelpers.format_cents(approved_cents)
        ),
      payout_handoff_confirm: dgettext("eyra-fund", "rewards_summary.payout.handoff.confirm"),
      payout_handoff_cancel: dgettext("eyra-fund", "rewards_summary.payout.handoff.cancel"),
      payout_verify_title: dgettext("eyra-fund", "rewards_summary.payout.verify.title"),
      payout_verify_body: dgettext("eyra-fund", "rewards_summary.payout.verify.body"),
      payout_verify_confirm: dgettext("eyra-fund", "rewards_summary.payout.verify.confirm"),
      payout_awaiting_title: dgettext("eyra-fund", "rewards_summary.payout.awaiting.title"),
      payout_awaiting_body: dgettext("eyra-fund", "rewards_summary.payout.awaiting.body"),
      payout_awaiting_confirm: dgettext("eyra-fund", "rewards_summary.payout.awaiting.confirm"),
      payout_in_progress: dgettext("eyra-fund", "rewards_summary.payout.in_progress"),
      payout_retry_button: dgettext("eyra-fund", "rewards_summary.payout.retry"),
      payout_manual: dgettext("eyra-fund", "rewards_summary.payout.manual"),
      donate_button: dgettext("eyra-fund", "rewards_summary.donate.button"),
      donate_handoff_title: dgettext("eyra-fund", "rewards_summary.donate.handoff.title"),
      donate_handoff_body:
        dgettext("eyra-fund", "rewards_summary.donate.handoff.body",
          amount: Assignment.CurrencyHelpers.format_cents(approved_cents)
        ),
      donate_handoff_confirm: dgettext("eyra-fund", "rewards_summary.donate.handoff.confirm"),
      donate_thanks: dgettext("eyra-fund", "rewards_summary.donate.thanks"),
      donate_failed: dgettext("eyra-fund", "rewards_summary.donate.failed"),
      donate_pending: dgettext("eyra-fund", "rewards_summary.donate.pending"),
      donate_in_progress: dgettext("eyra-fund", "rewards_summary.donate.in_progress"),
      donated_total: dgettext("eyra-fund", "rewards_summary.donate.total")
    }
  end

  def participated_labels do
    %{
      title: dgettext("eyra-home", "participated.title"),
      reward_label: dgettext("eyra-home", "participated.reward.label"),
      status: %{
        awaiting: dgettext("eyra-home", "participated.status.awaiting"),
        approved: dgettext("eyra-home", "participated.status.approved"),
        rejected: dgettext("eyra-home", "participated.status.rejected")
      }
    }
  end

  defp to_content_item(
         %Assignment.Model{
           id: assignment_id,
           crew: crew,
           info: %{title: title, subtitle: subtitle, image_id: image_id, subject_reward: reward}
         } = assignment,
         user
       ) do
    reward_row = Assignment.Public.get_reward(assignment, user)

    %{
      path: ~m"/assignment/#{assignment_id}",
      title: title || dgettext("eyra-home", "activities.fallback_title"),
      subtitle: subtitle || activity_quick_summary(crew, user),
      image_info: image_info(image_id),
      reward_cents: reward || 0,
      reward_status: reward_status(reward_row)
    }
  end

  defp activity_quick_summary(crew, user) do
    tasks = Crew.Public.list_tasks_for_user(crew, user)
    finished? = Crew.Public.tasks_finished?(Enum.map(tasks, & &1.id))

    if finished? do
      finished_at = most_recent_completed_at(tasks)
      get_quick_summary(finished_at)
    else
      case Crew.Public.get_member(crew, user) do
        %{inserted_at: timestamp} -> get_quick_summary(timestamp)
        _ -> ""
      end
    end
  end

  defp image_info(nil), do: nil
  defp image_info(image_id), do: Mica.ImageHelpers.get_image_info(image_id, 96, 64)

  defp reward_status(%{status: status})
       when status in [:reserved, :pending_approval],
       do: :awaiting

  # Everything from approval onwards reads the same to the participant: the
  # money is theirs. Whether it is still approved, locked on a payout, paid, or
  # donated is the rewards-summary card's business, not this card's.
  defp reward_status(%{status: status})
       when status in [:approved, :paid, :pending_payout, :donating, :donated],
       do: :approved

  defp reward_status(%{status: :rejected}), do: :rejected
  defp reward_status(_), do: nil

  defp most_recent_completed_at(tasks) do
    Enum.reduce(tasks, nil, fn %{completed_at: completed_at}, acc ->
      Timestamp.max(completed_at, acc)
    end)
  end

  defp get_quick_summary(nil), do: ""

  defp get_quick_summary(timestamp) do
    timestamp
    |> MicaWeb.UI.Timestamp.apply_timezone()
    |> MicaWeb.UI.Timestamp.humanize()
  end

  defp to_card(%Advert.Model{} = advert, assigns) do
    ViewModelBuilder.view_model(advert, {:marketplace, :card}, assigns)
  end
end
