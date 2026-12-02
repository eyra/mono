defmodule Next.Config.SigningKeyConfigTest do
  # Replaces the process environment while runtime.exs is evaluated.
  use ExUnit.Case, async: false

  alias Mica.RuntimeConfig.Snapshot
  alias Systems.Account.Auth.SigningKey

  # The config runtime.exs gives a release for the prod fixture with `overrides` on top.
  defp release_config(overrides) do
    env =
      "next/test/config/env/prod.env"
      |> Snapshot.read_env_file()
      |> Map.merge(overrides)

    Snapshot.evaluate("config/runtime.exs", env, :prod)
  end

  defp signing_keys(overrides), do: release_config(overrides)[:mica][SigningKey][:keys]

  defp encoded(%SigningKey{private_key_pem: pem}), do: Base.encode64(pem)

  test "without SIGNING_KEY no key is configured" do
    assert release_config(%{})[:mica][SigningKey] == nil
  end

  test "SIGNING_KEY_PREVIOUS alone configures no key" do
    previous = SigningKey.generate()

    assert release_config(%{"SIGNING_KEY_PREVIOUS" => encoded(previous)})[:mica][SigningKey] ==
             nil
  end

  test "an empty SIGNING_KEY with SIGNING_KEY_PREVIOUS configures no key, so the previous key never signs" do
    previous = SigningKey.generate()

    assert release_config(%{"SIGNING_KEY" => "", "SIGNING_KEY_PREVIOUS" => encoded(previous)})[
             :mica
           ][SigningKey] == nil
  end

  test "reads SIGNING_KEY as a base64-encoded PEM" do
    current = SigningKey.generate()

    assert signing_keys(%{"SIGNING_KEY" => encoded(current)}) == [current.private_key_pem]
  end

  test "reads base64 wrapped over several lines" do
    current = SigningKey.generate()

    wrapped =
      current |> encoded() |> String.graphemes() |> Enum.chunk_every(76) |> Enum.join("\n")

    assert signing_keys(%{"SIGNING_KEY" => wrapped}) == [current.private_key_pem]
  end

  test "puts SIGNING_KEY before SIGNING_KEY_PREVIOUS" do
    current = SigningKey.generate()
    previous = SigningKey.generate()

    assert signing_keys(%{
             "SIGNING_KEY" => encoded(current),
             "SIGNING_KEY_PREVIOUS" => encoded(previous)
           }) == [current.private_key_pem, previous.private_key_pem]
  end

  test "ignores an empty SIGNING_KEY_PREVIOUS" do
    current = SigningKey.generate()

    assert signing_keys(%{"SIGNING_KEY" => encoded(current), "SIGNING_KEY_PREVIOUS" => ""}) ==
             [current.private_key_pem]
  end

  test "refuses a SIGNING_KEY that isn't base64, naming the variable and not its value" do
    error =
      assert_raise RuntimeError, fn -> release_config(%{"SIGNING_KEY" => "not base64!"}) end

    assert error.message =~ "SIGNING_KEY is not"
    refute error.message =~ "not base64!"
  end

  test "refuses a SIGNING_KEY that isn't an EC P-256 key, naming the variable and not its value" do
    value = Base.encode64("not a key")

    error = assert_raise RuntimeError, fn -> release_config(%{"SIGNING_KEY" => value}) end

    assert error.message =~ "SIGNING_KEY is not"
    refute error.message =~ value
  end

  test "refuses a malformed SIGNING_KEY_PREVIOUS, naming that variable" do
    current = SigningKey.generate()

    error =
      assert_raise RuntimeError, fn ->
        release_config(%{
          "SIGNING_KEY" => encoded(current),
          "SIGNING_KEY_PREVIOUS" => Base.encode64("not a key")
        })
      end

    assert error.message =~ "SIGNING_KEY_PREVIOUS is not"
  end
end
