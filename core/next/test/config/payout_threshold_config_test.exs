defmodule Next.Config.PayoutThresholdConfigTest do
  # Replaces the process environment while runtime.exs is evaluated.
  use ExUnit.Case, async: false

  alias Mica.RuntimeConfig.Snapshot

  # The config runtime.exs gives a release for the prod fixture with `overrides` on top.
  defp release_config(overrides) do
    env =
      "next/test/config/env/prod.env"
      |> Snapshot.read_env_file()
      |> Map.merge(overrides)

    Snapshot.evaluate("config/runtime.exs", env, :prod)
  end

  test "without PAYOUT_THRESHOLD_CENTS the payout threshold is 500 cents (€5)" do
    assert release_config(%{})[:mica][:payout_threshold_cents] == 500
  end

  test "PAYOUT_THRESHOLD_CENTS sets the payout threshold in cents" do
    assert release_config(%{"PAYOUT_THRESHOLD_CENTS" => "1"})[:mica][:payout_threshold_cents] ==
             1

    assert release_config(%{"PAYOUT_THRESHOLD_CENTS" => "1000"})[:mica][:payout_threshold_cents] ==
             1000
  end

  test "refuses a value that is not a whole number of cents of at least 1" do
    for bad <- ["0", "-5", "+5", "0500", "5.00", "€5", "five", "", " 1"] do
      error =
        assert_raise RuntimeError, fn ->
          release_config(%{"PAYOUT_THRESHOLD_CENTS" => bad})
        end

      assert error.message ==
               "PAYOUT_THRESHOLD_CENTS must be a whole number of cents, at least 1"
    end
  end
end
