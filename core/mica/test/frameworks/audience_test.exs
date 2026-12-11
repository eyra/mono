defmodule Frameworks.AudienceTest do
  # The tests put their own selectors in the composition
  use Mica.DataCase, async: false

  alias Frameworks.Audience

  defmodule MatchSelector do
    @behaviour Frameworks.Audience.Selector
    def name, do: :match
    def holds?(arg, %{id: id}), do: arg == id
  end

  defmodule AnyoneSelector do
    @behaviour Frameworks.Audience.Selector
    def name, do: :anyone
    def holds?(_arg, _user), do: true
  end

  setup do
    previous =
      Mica.SaaS.put_composition(
        audience_selectors: %{match: MatchSelector, anyone: AnyoneSelector}
      )

    on_exit(fn -> Mica.SaaS.put_composition(previous) end)
    %{user: Factories.insert!(:creator)}
  end

  describe "everyone/0" do
    test "allows every user", %{user: user} do
      assert Audience.allows?(Audience.everyone(), user)
    end
  end

  describe "allows?/2" do
    test "doesn't allow a visitor without an account" do
      refute Audience.allows?(Audience.everyone(), nil)
      refute Audience.allows?(Audience.new(anyone: nil), nil)
    end

    test "asks the selector the condition names, with its argument", %{user: user} do
      assert Audience.allows?(Audience.new(match: user.id), user)
      refute Audience.allows?(Audience.new(match: user.id + 1), user)
    end

    test "allows only a user who meets every condition", %{user: user} do
      assert Audience.allows?(Audience.new(anyone: nil, match: user.id), user)
      refute Audience.allows?(Audience.new(anyone: nil, match: user.id + 1), user)
    end

    test "a condition whose selector the SaaS doesn't offer lets no one in and is logged",
         %{user: user} do
      audience = Audience.new(anyone: nil, no_such_selector: :anything)

      log =
        ExUnit.CaptureLog.capture_log(fn ->
          refute Audience.allows?(audience, user)
        end)

      assert log =~ "no selector :no_such_selector"
    end
  end

  describe "unknown_selectors/1" do
    test "names the selectors the SaaS doesn't offer, once each" do
      audience = Audience.new(anyone: nil, gone: 1, gone: 2, other: :x)

      assert Audience.unknown_selectors(audience) == [:gone, :other]
      assert Audience.unknown_selectors(Audience.new(match: 1)) == []
    end
  end

  describe "new/1" do
    test "refuses a condition that isn't {selector, arg} with an atom selector" do
      assert_raise ArgumentError, fn -> Audience.new([{"match", 1}]) end
      assert_raise ArgumentError, fn -> Audience.new([:match]) end
    end
  end
end
