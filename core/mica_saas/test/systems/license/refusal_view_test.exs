defmodule MicaSaas.Systems.License.RefusalViewTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias Systems.License
  alias Systems.License.RefusalView

  defp render(action, reasons) do
    render_component(RefusalView, id: "license-refusal", action: action, reasons: reasons)
  end

  defp texts(html, selector) do
    html
    |> Floki.parse_document!()
    |> Floki.find(selector)
    |> Enum.map(&(&1 |> Floki.text() |> String.split() |> Enum.join(" ")))
  end

  describe "publish" do
    @blocked "[data-testid='publish-blocked']"
    @reason "[data-testid='publish-blocked-reason']"
    @help "[data-testid='publish-blocked-help']"

    test "says the one reason as body text, with what to ask the helpdesk for" do
      html = render(:publish, [{:no_license, :publish}])

      assert texts(html, "#{@blocked} p #{@reason}") == ["You don't have the license to publish."]
      assert texts(html, "#{@blocked} p #{@help}") == ["Ask for it through the helpdesk."]

      assert texts(html, "#{@blocked} li") == []
    end

    test "lists several reasons as short bullets, with one helpdesk line" do
      reasons = [:no_research_institute, {:license_ended, :publish}]
      html = render(:publish, reasons)

      assert texts(html, "#{@blocked} li#{@reason}") == Enum.map(reasons, &License.Reason.text/1)
      assert texts(html, "#{@blocked} p#{@help}") == [License.Reason.help_several()]
    end

    test "titles it can't be published yet and offers the helpdesk" do
      html = render(:publish, [{:no_license, :publish}])

      assert texts(html, "[data-testid='publish-blocked-title']") == ["Can't publish yet"]
      assert html =~ ~s(data-testid="publish-helpdesk-button")
      assert html =~ "/support/helpdesk"
    end
  end

  describe "pay-in" do
    @blocked "[data-testid='pay-in-blocked']"
    @reason "[data-testid='pay-in-blocked-reason']"
    @help "[data-testid='pay-in-blocked-help']"

    test "says the one reason as body text, with what to ask the helpdesk for" do
      reason = {:no_license, :pay_in}
      html = render(:pay_in, [reason])

      assert texts(html, @reason) == ["You don't have the license to pay in."]
      assert texts(html, @help) == ["Ask for it through the helpdesk."]
      assert texts(html, "#{@blocked} li") == []
    end

    test "lists both reasons as short bullets, with one helpdesk line" do
      reasons = [:no_research_institute, {:no_license, :pay_in}]
      html = render(:pay_in, reasons)

      assert texts(html, "#{@blocked} li#{@reason}") == Enum.map(reasons, &License.Reason.text/1)
      assert texts(html, "#{@blocked} p#{@help}") == [License.Reason.help_several()]
    end

    test "titles it can't pay in yet and offers the helpdesk" do
      html = render(:pay_in, [:no_research_institute])

      assert texts(html, "[data-testid='pay-in-blocked-title']") == ["Can't pay in yet"]
      assert html =~ ~s(data-testid="pay-in-helpdesk-button")
      assert html =~ "/support/helpdesk"
    end
  end
end
