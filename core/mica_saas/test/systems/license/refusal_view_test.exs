defmodule MicaSaas.Systems.License.RefusalViewTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias Systems.License
  alias Systems.License.RefusalView

  defp render(action, reasons) do
    render_component(RefusalView, id: "license-refusal", action: action, reasons: reasons)
  end

  defp reasons(action, reasons, selector) do
    action
    |> render(reasons)
    |> Floki.parse_document!()
    |> Floki.find(selector)
    |> Enum.map(&(&1 |> Floki.text() |> String.trim()))
  end

  describe "publish" do
    @reason "[data-testid='publish-blocked-reason']"

    test "lists the one reason, with who can help" do
      assert reasons(:publish, [{:no_license, :publish}], @reason) == [
               "You don't have the Publish license. Ask support for it through the helpdesk."
             ]
    end

    test "lists every reason at once" do
      reasons = [:no_research_institute, {:license_ended, :publish}]

      assert reasons(:publish, reasons, @reason) == Enum.map(reasons, &License.Reason.text/1)
    end

    test "says publishing can't happen now and offers the helpdesk" do
      html = render(:publish, [])

      assert html =~ ~s(data-testid="publish-blocked")
      assert html =~ "You can&#39;t publish this now"
      assert html =~ ~s(data-testid="publish-helpdesk-button")
      assert html =~ "/support/helpdesk"
    end
  end

  describe "pay-in" do
    @reason "[data-testid='pay-in-blocked-reason']"

    test "lists the one reason" do
      assert reasons(:pay_in, [{:no_license, :pay_in}], @reason) == [
               License.Reason.text({:no_license, :pay_in})
             ]
    end

    test "lists both reasons" do
      reasons = [:no_research_institute, {:no_license, :pay_in}]

      assert reasons(:pay_in, reasons, @reason) == Enum.map(reasons, &License.Reason.text/1)
    end

    test "says paying in can't happen yet and offers the helpdesk" do
      html = render(:pay_in, [:no_research_institute])

      assert html =~ ~s(data-testid="pay-in-blocked")
      assert html =~ "You can&#39;t pay in yet"
      assert html =~ ~s(data-testid="pay-in-helpdesk-button")
      assert html =~ "/support/helpdesk"
    end
  end
end
