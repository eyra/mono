defmodule MicaSaasWeb.Features.PoolResearchersTest do
  @moduledoc """
  The Researchers tab on the pool admin page, in the browser: the row of a
  researcher just added stays filled while their address is typed again.
  LiveView's own tests render on the server and can't see this.
  """
  use MicaSaasWeb.FeatureCase

  alias Systems.Account

  @search_input "#researchers_editor_search_bar_form input[name='query']"

  @tag :feature
  feature "a researcher's row keeps its text when their address is typed again", %{
    session: session
  } do
    password = Factories.valid_user_password()
    owner = create_confirmed_user("owner@uni.test", password, creator: true)
    pool = Factories.insert!(:pool, %{name: "Citizens", director: :citizen})
    Mica.Authorization.assign_role(owner, pool.org, :owner)

    researcher =
      Factories.insert!(:creator, %{
        email: "ada@uni.test",
        profile: %Account.UserProfileModel{fullname: "Ada Lovelace"}
      })

    add_button = "[phx-click='add'][phx-value-item='#{researcher.id}']"
    remove_button = "[phx-click='remove'][phx-value-item='#{researcher.id}']"

    session
    |> sign_in(owner, password)
    |> visit("/pool/#{pool.id}/content?tab=researchers")
    |> assert_connected("[data-testid='pool-researchers-empty']")
    |> fill_in(Query.css(@search_input), with: researcher.email)
    |> assert_has(Query.css(add_button))
    |> click(Query.css(add_button))
    |> assert_has(Query.css(remove_button))
    |> fill_in(Query.css(@search_input), with: researcher.email)
    |> assert_has(Query.css("[data-testid='people-search-message']"))
    |> assert_has(Query.css("#researchers_editor table", text: researcher.email))
    |> assert_has(Query.css("#researchers_editor table", text: "Invited by"))
    |> assert_has(Query.css(remove_button))
  end
end
