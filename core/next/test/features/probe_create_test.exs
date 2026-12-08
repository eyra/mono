defmodule NextWeb.Features.ProbeCreateTest do
  @moduledoc """
  Feature tests for creating a Cognitive screening (Probe) project item,
  which is behind the `:probe` feature flag, and for its workflow.
  """
  use NextWeb.FeatureCase
  use Mica.FeatureFlags.Test

  @card_selector "[data-testid^='card_']"
  # A project also shows its Data card; unlike that one, an item's card has actions.
  @item_card_selector "[id^='card-']:has([data-testid^='show_more__action__card_']) [data-testid^='card_']"
  @probe_selector "[data-testid='selector-item-probe']"

  @tag :feature
  feature "researcher can create a Cognitive screening assignment when :probe is on",
          %{session: session} do
    set_feature_flag(:probe, true)

    session
    |> open_create_item_dialog()
    |> assert_has(Query.css(@probe_selector, text: "Cognitive screening"))
    |> click(Query.css(@probe_selector))
    |> click(Query.css("[data-testid='create-item-button']"))
    |> assert_has(Query.css(@card_selector, count: 1, text: "Cognitive screening"))
  end

  @tag :feature
  feature "researcher cannot pick Cognitive screening when :probe is off", %{session: session} do
    set_feature_flag(:probe, false)

    session
    |> open_create_item_dialog()
    |> assert_has(Query.css("[data-testid='selector-item-data_donation']"))
    |> refute_has(Query.css(@probe_selector))
  end

  # The platform (group) field applies to data donation, not to cognitive tasks.
  @tag :feature
  feature "a cognitive task in a Cognitive screening workflow has no platform field",
          %{session: session} do
    set_feature_flag(:probe, true)

    session
    |> open_create_item_dialog()
    |> click(Query.css(@probe_selector))
    |> click(Query.css("[data-testid='create-item-button']"))
    |> assert_has(Query.css(@item_card_selector, count: 1))
    |> click(Query.css(@item_card_selector))
    |> assert_has(Query.css("[data-tab-fit]"))
    |> click_tab("assignment-tab-workflow")
    |> assert_has(Query.css("[data-testid='add-library-item-cognitive_tool']"))
    |> click(Query.css("[data-testid='add-library-item-cognitive_tool']"))
    |> assert_has(Query.css(".cell-expand-button"))
    |> click(Query.css(".cell-expand-button"))
    |> assert_has(Query.css("form[id$='_item_form']"))
    |> refute_has(Query.css("[data-testid$='_item_form_group']"))
  end

  defp open_create_item_dialog(session) do
    password = Factories.valid_user_password()

    researcher =
      Factories.insert!(:member, %{
        password: password,
        confirmed_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second),
        creator: true
      })

    session
    |> visit("/user/signin?tab=creator")
    |> fill_in(Query.css("[data-testid='signin-email-input']"), with: researcher.email)
    |> fill_in(Query.css("[data-testid='signin-password-input']"), with: password)
    |> click(Query.css("[data-testid='signin-submit-button']"))
    |> assert_path_changed_from("/user/signin")
    |> assert_connected("[data-testid='create-first-project-button']")
    |> click(Query.css("[data-testid='create-first-project-button']"))
    |> assert_has(Query.css(@card_selector, count: 1))
    |> click(Query.css(@card_selector))
    |> assert_has(Query.css("[data-testid='add-item-button']"))
    |> click(Query.css("[data-testid='add-item-button']"))
  end
end
