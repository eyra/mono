defmodule MicaSaas.Systems.Content.PublishBlockedViewTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias Systems.Content.PublishBlockedView
  alias Systems.License

  @reason "[data-testid='publish-blocked-reason']"

  defp reasons(reasons) do
    PublishBlockedView
    |> render_component(id: "publish-blocked", reasons: reasons)
    |> Floki.parse_document!()
    |> Floki.find(@reason)
    |> Enum.map(&(&1 |> Floki.text() |> String.trim()))
  end

  test "lists the one reason, with who can help" do
    assert reasons([{:no_license, :publish}]) == [
             "You don't have the Publish license. Ask support for it through the helpdesk."
           ]
  end

  test "lists every reason at once" do
    reasons = [:no_research_institute, {:license_ended, :publish}]

    assert reasons(reasons) == Enum.map(reasons, &License.Reason.text/1)
  end

  test "offers the helpdesk" do
    html = render_component(PublishBlockedView, id: "publish-blocked", reasons: [])

    assert html =~ ~s(data-testid="publish-helpdesk-button")
    assert html =~ "/support/helpdesk"
  end
end
