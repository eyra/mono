defmodule Systems.Account.Auth.SigningKeyTest do
  # Replaces the app's signing keys while each test runs.
  use ExUnit.Case, async: false

  alias Assent.JWTAdapter.AssentJWT
  alias Systems.Account.Auth.SigningKey

  @config SigningKey

  setup do
    configured = Mica.Env.get(@config)
    on_exit(fn -> restore(configured) end)
  end

  defp restore(nil), do: Application.delete_env(:mica, @config)
  defp restore(configured), do: Mica.Env.put(@config, configured)

  defp configure(keys), do: Mica.Env.put(@config, keys: Enum.map(keys, & &1.private_key_pem))

  defp verify(token, %SigningKey{public_jwk: public_jwk}),
    do: AssentJWT.verify(token, public_jwk, json_library: Jason)

  defp pkcs8(%SigningKey{private_key_pem: pem}) do
    [entry] = :public_key.pem_decode(pem)
    private_key = :public_key.pem_entry_decode(entry)
    :public_key.pem_encode([:public_key.pem_entry_encode(:PrivateKeyInfo, private_key)])
  end

  describe "parse_pem/1" do
    test "reads an EC P-256 private key as SEC 1 and as PKCS #8, with the same key ID" do
      key = SigningKey.generate()

      assert %SigningKey{kid: kid} = SigningKey.parse_pem(key.private_key_pem)
      assert %SigningKey{kid: ^kid} = SigningKey.parse_pem(pkcs8(key))
      assert kid == key.kid
    end

    test "refuses an RSA key" do
      rsa = :public_key.generate_key({:rsa, 2048, 65_537})
      pem = :public_key.pem_encode([:public_key.pem_entry_encode(:RSAPrivateKey, rsa)])

      assert SigningKey.parse_pem(pem) == :error
    end

    test "refuses an EC key on another curve" do
      p384 = :public_key.generate_key({:namedCurve, :secp384r1})
      pem = :public_key.pem_encode([:public_key.pem_entry_encode(:ECPrivateKey, p384)])

      assert SigningKey.parse_pem(pem) == :error
    end

    test "refuses two keys in one PEM" do
      %SigningKey{private_key_pem: pem} = SigningKey.generate()

      assert SigningKey.parse_pem(pem <> pem) == :error
    end

    test "refuses a PEM block that holds no key" do
      pem = "-----BEGIN EC PRIVATE KEY-----\nbm90IGEga2V5\n-----END EC PRIVATE KEY-----\n"

      assert SigningKey.parse_pem(pem) == :error
    end

    test "refuses text that isn't PEM" do
      assert SigningKey.parse_pem("not a key") == :error
    end

    test "refuses an empty string" do
      assert SigningKey.parse_pem("") == :error
    end

    test "crashes on nil" do
      assert_raise FunctionClauseError, fn -> SigningKey.parse_pem(Process.get(:unused, nil)) end
    end
  end

  describe "from_pem!/1" do
    test "raises without naming the key" do
      error = assert_raise ArgumentError, fn -> SigningKey.from_pem!("not a key") end

      refute error.message =~ "not a key"
    end
  end

  test "the public JWK holds the public key and the key ID, never the private key" do
    %SigningKey{kid: kid, public_jwk: jwk} = SigningKey.generate()

    assert %{"kty" => "EC", "crv" => "P-256", "alg" => "ES256", "use" => "sig", "kid" => ^kid} =
             jwk

    assert Map.keys(jwk) |> Enum.sort() == ~w(alg crv kid kty use x y)
  end

  test "the key ID is the RFC 7638 thumbprint of the public key" do
    %SigningKey{kid: kid, public_jwk: %{"x" => x, "y" => y}} = SigningKey.generate()
    members = ~s({"crv":"P-256","kty":"EC","x":"#{x}","y":"#{y}"})

    assert kid == Base.url_encode64(:crypto.hash(:sha256, members), padding: false)
  end

  test "inspecting a key shows its key ID, not its private key" do
    key = SigningKey.generate()
    inspected = inspect(key)

    assert inspected =~ key.kid
    refute inspected =~ "PRIVATE KEY"
    refute inspected =~ String.slice(key.private_key_pem, 40, 20)
  end

  describe "sign/1 and key_set/0" do
    test "sign with the current key, naming its key ID" do
      current = SigningKey.generate()
      configure([current, SigningKey.generate()])

      assert {:ok, token} = SigningKey.sign(%{"sub" => "member-1"})

      assert {:ok, %{verified?: true, header: header, claims: %{"sub" => "member-1"}}} =
               verify(token, current)

      assert %{"alg" => "ES256", "kid" => kid} = header
      assert kid == current.kid
    end

    test "names the token's type in its header when asked" do
      configure([SigningKey.generate()])

      {:ok, token} = SigningKey.sign(%{"sub" => "member-1"}, typ: "questionnaire-launch+jwt")

      assert {:ok, %{header: %{"typ" => "questionnaire-launch+jwt"}}} =
               AssentJWT.verify(token, nil, json_library: Jason)
    end

    test "publish every configured key, current first" do
      current = SigningKey.generate()
      previous = SigningKey.generate()
      configure([current, previous])

      assert SigningKey.key_set() == %{"keys" => [current.public_jwk, previous.public_jwk]}
    end

    test "a token signed before a rotation still checks out against the published key set" do
      old = SigningKey.generate()
      configure([old])
      {:ok, token} = SigningKey.sign(%{"sub" => "member-1"})

      configure([SigningKey.generate(), old])

      {:ok, %{header: %{"kid" => kid}}} = verify(token, old)
      %{"keys" => published} = SigningKey.key_set()
      jwk = Enum.find(published, &(&1["kid"] == kid))

      assert {:ok, %{verified?: true}} = AssentJWT.verify(token, jwk, json_library: Jason)
    end

    test "without keys, nothing is signed and the key set is empty" do
      Mica.Env.put(@config, keys: [])

      assert SigningKey.sign(%{"sub" => "member-1"}) == {:error, :no_signing_key}
      assert SigningKey.key_set() == %{"keys" => []}
    end

    test "a generated key is made once and then kept" do
      Mica.Env.put(@config, keys: :generated)

      assert [%SigningKey{kid: kid}] = SigningKey.keys()
      assert [%SigningKey{kid: ^kid}] = SigningKey.keys()
      assert {:ok, token} = SigningKey.sign(%{"sub" => "member-1"})

      assert {:ok, %{header: %{"kid" => ^kid}}} =
               AssentJWT.verify(token, nil, json_library: Jason)
    end

    test "crashes on claims that aren't a map" do
      assert_raise FunctionClauseError, fn ->
        SigningKey.sign(Process.get(:unused, [{"sub", "member-1"}]))
      end
    end

    test "without any configuration, nothing is signed and the key set is empty" do
      Application.delete_env(:mica, @config)

      assert SigningKey.sign(%{"sub" => "member-1"}) == {:error, :no_signing_key}
      assert SigningKey.key_set() == %{"keys" => []}
    end
  end
end
