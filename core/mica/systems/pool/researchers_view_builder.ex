defmodule Systems.Pool.ResearchersViewBuilder do
  @moduledoc """
  ViewBuilder for `Pool.ResearchersView`, the Researchers tab on the pool admin
  page. Feeds `Account.PeopleEditorComponent`:
  - people: the researchers on the pool's list, oldest first
  - info: who invited each researcher and when
  - find_user: the exact-email lookup on the server; an account that isn't a
    researcher account comes back as the message that only researcher accounts
    can be invited
  - empty_message: the explanation shown while the list is empty

  The list and the lookup are only for whoever can manage the pool, checked
  again on every refresh and every lookup: someone whose manage rights went
  while the tab is open gets no new list and finds nobody.
  """
  use Gettext, backend: MicaWeb.Gettext

  alias MicaWeb.UI.Timestamp
  alias Systems.Account
  alias Systems.Pool

  def view_model(%Pool.Model{} = pool, %{current_user: user} = assigns) do
    if Pool.Public.can_manage?(pool, user) do
      manager_view_model(pool, user)
    else
      Map.get(assigns, :vm) || view_model_without_list()
    end
  end

  defp manager_view_model(pool, user) do
    researchers = Pool.Public.list_researchers(pool)

    %{
      title: dgettext("eyra-pool", "researchers.title"),
      people: Enum.map(researchers, & &1.user),
      info: Map.new(researchers, &{&1.user.id, invited_info(&1)}),
      find_user: &find_researcher(pool, user, &1),
      confirm_remove_text: dgettext("eyra-pool", "researchers.remove.confirm.text"),
      empty_message: empty_message(researchers),
      participant_account_message: participant_account_message()
    }
  end

  defp view_model_without_list do
    %{
      title: dgettext("eyra-pool", "researchers.title"),
      people: [],
      info: %{},
      find_user: fn _email -> nil end,
      confirm_remove_text: dgettext("eyra-pool", "researchers.remove.confirm.text"),
      empty_message: nil,
      participant_account_message: participant_account_message()
    }
  end

  defp find_researcher(pool, user, email) do
    if Pool.Public.can_manage?(pool, user), do: find_researcher(email), else: nil
  end

  defp find_researcher(email) do
    case Account.Public.get_user_by_email(email) do
      nil -> nil
      user -> if Pool.Public.researcher_account?(user), do: user, else: participant_account()
    end
  end

  defp participant_account, do: {:error, participant_account_message()}

  defp participant_account_message,
    do: dgettext("eyra-pool", "researchers.participant_account.message")

  defp empty_message([]), do: dgettext("eyra-pool", "researchers.empty.message")
  defp empty_message(_researchers), do: nil

  defp invited_info(%{invited_at: invited_at, invited_by: nil}) do
    dgettext("eyra-pool", "researchers.invited.info", date: local_date(invited_at))
  end

  defp invited_info(%{invited_at: invited_at, invited_by: invited_by}) do
    dgettext("eyra-pool", "researchers.invited.by.info",
      name: Account.User.label(invited_by),
      date: local_date(invited_at)
    )
  end

  defp local_date(invited_at),
    do: invited_at |> Timestamp.apply_timezone() |> Timestamp.humanize()
end
