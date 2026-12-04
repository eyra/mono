defmodule Next.ReferenceSurveyHost.JWT do
  @moduledoc """
  The reference survey host's keys and JSON Web Tokens, with nothing but Erlang's
  `:public_key` and a JSON library: what a survey host needs from a JWT library.

  The host signs with one RSA key (`RS256`): the ID tokens of its sign-in and its result
  tokens. It verifies Next's launch tokens, which Next signs with `ES256` or `RS256`.
  """

  @algorithms ["ES256", "RS256"]

  defmodule Key do
    @moduledoc false
    defstruct [:kid, :private_key, :public_jwk]
  end

  @doc "A new RSA key with its public JWK."
  def generate_key do
    {:RSAPrivateKey, _, n, e, _, _, _, _, _, _, _} =
      private_key = :public_key.generate_key({:rsa, 2048, 65_537})

    kid = 12 |> :crypto.strong_rand_bytes() |> b64()

    public_jwk = %{
      "kty" => "RSA",
      "use" => "sig",
      "alg" => "RS256",
      "kid" => kid,
      "n" => b64(:binary.encode_unsigned(n)),
      "e" => b64(:binary.encode_unsigned(e))
    }

    %Key{kid: kid, private_key: private_key, public_jwk: public_jwk}
  end

  @doc "Signs `claims` with `key`, with `typ` in the header when given."
  def sign(%Key{kid: kid, private_key: private_key}, claims, typ \\ nil) do
    header = %{"alg" => "RS256", "kid" => kid} |> put_typ(typ)
    input = b64(Jason.encode!(header)) <> "." <> b64(Jason.encode!(claims))
    input <> "." <> b64(:public_key.sign(input, :sha256, private_key))
  end

  defp put_typ(header, nil), do: header
  defp put_typ(header, typ), do: Map.put(header, "typ", typ)

  @doc """
  Reads a token's header without trusting it: `{:ok, header}` when it has an allowed
  algorithm, the type `typ` and a `kid`. Any `jku`, `x5u`, `jwk` or `x5c` in it is ignored:
  keys come only from the key set the host was configured with.
  """
  def header(token, typ) do
    with [header, _claims, _signature] <- String.split(token, "."),
         {:ok, json} <- Base.url_decode64(header, padding: false),
         {:ok, %{"alg" => alg, "typ" => ^typ, "kid" => kid} = header}
         when alg in @algorithms and is_binary(kid) <- Jason.decode(json) do
      {:ok, header}
    else
      _ -> {:error, :invalid_header}
    end
  end

  @doc "Verifies `token`'s signature with `jwk` and returns its claims."
  def verify(token, %{"kid" => _} = jwk) do
    with [header, claims, signature] <- String.split(token, "."),
         {:ok, %{"alg" => alg}} <- decode(header),
         {:ok, signature} <- Base.url_decode64(signature, padding: false),
         true <- valid_signature?(alg, header <> "." <> claims, signature, jwk) do
      decode(claims)
    else
      _ -> {:error, :invalid_signature}
    end
  end

  defp decode(part) do
    with {:ok, json} <- Base.url_decode64(part, padding: false),
         {:ok, %{} = map} <- Jason.decode(json) do
      {:ok, map}
    else
      _ -> :error
    end
  end

  defp valid_signature?("RS256", input, signature, %{"kty" => "RSA", "n" => n, "e" => e}) do
    key = {:RSAPublicKey, integer(n), integer(e)}
    :public_key.verify(input, :sha256, signature, key)
  end

  defp valid_signature?(
         "ES256",
         input,
         <<r::unsigned-big-256, s::unsigned-big-256>>,
         %{"kty" => "EC", "crv" => "P-256", "x" => x, "y" => y}
       ) do
    point =
      <<4>> <> Base.url_decode64!(x, padding: false) <> Base.url_decode64!(y, padding: false)

    key = {{:ECPoint, point}, {:namedCurve, {1, 2, 840, 10_045, 3, 1, 7}}}
    der = :public_key.der_encode(:"ECDSA-Sig-Value", {:"ECDSA-Sig-Value", r, s})
    :public_key.verify(input, :sha256, der, key)
  end

  defp valid_signature?(_alg, _input, _signature, _jwk), do: false

  defp integer(b64), do: b64 |> Base.url_decode64!(padding: false) |> :binary.decode_unsigned()

  @doc "A random identifier, for `jti`s, codes and session IDs."
  def random_id, do: 16 |> :crypto.strong_rand_bytes() |> b64()

  defp b64(binary), do: Base.url_encode64(binary, padding: false)
end
