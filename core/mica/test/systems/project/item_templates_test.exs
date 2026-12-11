defmodule Systems.Project.ItemTemplatesTest do
  use Mica.DataCase, async: true

  alias Frameworks.Audience
  alias Systems.Project.ItemTemplates

  setup do
    %{researcher: Factories.insert!(:creator)}
  end

  describe "allowed?/2" do
    test "allows a template whose Audience has no conditions to every researcher", ctx do
      assert ItemTemplates.allowed?(:data_donation, ctx.researcher)
    end

    test "allows an unknown template to no one, without raising", ctx do
      refute ItemTemplates.allowed?(:no_such_template, ctx.researcher)
      refute ItemTemplates.allowed?(:empty, ctx.researcher)
    end
  end

  describe "allowed?/3" do
    test "needs the feature flag on, also for an Audience without conditions", ctx do
      assert ItemTemplates.allowed?(true, Audience.everyone(), ctx.researcher)
      refute ItemTemplates.allowed?(false, Audience.everyone(), ctx.researcher)
    end

    test "needs the Audience to allow the user", ctx do
      refute ItemTemplates.allowed?(
               true,
               Audience.new(pool_member: :no_such_pool),
               ctx.researcher
             )

      refute ItemTemplates.allowed?(true, Audience.everyone(), nil)
    end
  end

  test "every assignment template's Audience names only selectors the SaaS offers" do
    for id <- Systems.Assignment.Templates.values() do
      audience =
        id
        |> Systems.Assignment.Private.get_template()
        |> Systems.Assignment.Template.audience()

      assert Audience.unknown_selectors(audience) == [], inspect(id)
    end
  end
end
