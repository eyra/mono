defmodule Systems.Account.Auth.SigningKey do
  @moduledoc """
  The host's signing keys: it signs tokens it hands to other parties about a user (such as
  a questionnaire launch for a survey host) and publishes the public keys at
  `/.well-known/jwks.json`, so they can check them.

  Keys are configured as PEM-encoded EC P-256 private keys (`ES256`), current first:

      config :mica, Systems.Account.Auth.SigningKey, keys: [current_pem, previous_pem]

  The host signs with the current key and publishes all of them, so a token signed just
  before a rotation still checks out. Without keys the key set is empty and `sign/1`
  returns `{:error, :no_signing_key}`. Development and tests configure `keys: :generated`:
  one random key, made on first use and kept until the app stops.

  A key's ID is the RFC 7638 thumbprint of its public JWK, so it follows from the key and
  needs no configuration. The private key never leaves the struct: `inspect/2` hides it.
  """

  @enforce_keys [:kid, :private_key_pem, :public_jwk]
  defstruct [:kid, :private_key_pem, :public_jwk]

  @type t :: %__MODULE__{kid: String.t(), private_key_pem: String.t(), public_jwk: map()}

  @alg "ES256"

  # secp256r1, the curve of ES256
  @p256 {1, 2, 840, 10_045, 3, 1, 7}

  @doc "The configured keys, current first."
  @spec keys() :: [t()]
  def keys do
    case __MODULE__ |> Mica.Env.get([]) |> Keyword.get(:keys, []) do
      :generated -> [generated()]
      pems -> Enum.map(pems, &from_pem!/1)
    end
  end

  defp generated do
    case :persistent_term.get(__MODULE__, nil) do
      %__MODULE__{} = key ->
        key

      nil ->
        key = generate()
        :persistent_term.put(__MODULE__, key)
        key
    end
  end

  @doc "The public keys as a JWK Set (RFC 7517)."
  @spec key_set() :: %{String.t() => [map()]}
  def key_set, do: %{"keys" => Enum.map(keys(), & &1.public_jwk)}

  @doc """
  A JWT with `claims`, signed with the current key. Its header names the key's `kid` and
  the token's type: `typ` (default `"JWT"`), so a party can tell one kind of token from
  another (RFC 8725, explicit typing).
  """
  @spec sign(map(), keyword()) :: {:ok, String.t()} | {:error, term()}
  def sign(claims, opts \\ []) when is_map(claims) and is_list(opts) do
    case keys() do
      [%__MODULE__{} = key | _previous] ->
        {:ok, compact_jws(key, claims, Keyword.get(opts, :typ, "JWT"))}

      [] ->
        {:error, :no_signing_key}
    end
  end

  # RFC 7515 compact serialisation; an ES256 signature is r and s, 32 bytes each (RFC 7518 3.4)
  defp compact_jws(%__MODULE__{kid: kid, private_key_pem: pem}, claims, typ) do
    header = %{"alg" => @alg, "kid" => kid, "typ" => typ}
    signing_input = base64url(Jason.encode!(header)) <> "." <> base64url(Jason.encode!(claims))

    {:"ECDSA-Sig-Value", r, s} =
      signing_input
      |> :public_key.sign(:sha256, private_key(pem))
      |> then(&:public_key.der_decode(:"ECDSA-Sig-Value", &1))

    signing_input <> "." <> base64url(<<r::unsigned-big-256, s::unsigned-big-256>>)
  end

  defp private_key(pem) do
    [entry] = :public_key.pem_decode(pem)
    :public_key.pem_entry_decode(entry)
  end

  @doc """
  A key from one PEM-encoded EC P-256 private key (SEC 1 `EC PRIVATE KEY` or PKCS #8
  `PRIVATE KEY`), or `:error` for anything else.
  """
  @spec parse_pem(String.t()) :: t() | :error
  def parse_pem(pem) when is_binary(pem) do
    case :public_key.pem_decode(pem) do
      [entry] -> entry |> :public_key.pem_entry_decode() |> from_private_key(pem)
      _ -> :error
    end
  rescue
    _ -> :error
  end

  @doc "Like `parse_pem/1`, but raises for anything but an EC P-256 private key."
  @spec from_pem!(String.t()) :: t()
  def from_pem!(pem) do
    case parse_pem(pem) do
      %__MODULE__{} = key -> key
      :error -> raise ArgumentError, "expected one PEM-encoded EC P-256 private key"
    end
  end

  @doc "A new random key, for development and tests."
  @spec generate() :: t()
  def generate do
    private_key = :public_key.generate_key({:namedCurve, @p256})
    from_pem!(:public_key.pem_encode([:public_key.pem_entry_encode(:ECPrivateKey, private_key)]))
  end

  defp from_private_key(
         {:ECPrivateKey, _version, _private, {:namedCurve, @p256},
          <<4, x::binary-32, y::binary-32>>, _attributes},
         pem
       ) do
    public_jwk = %{"kty" => "EC", "crv" => "P-256", "x" => base64url(x), "y" => base64url(y)}
    kid = thumbprint(public_jwk)

    %__MODULE__{
      kid: kid,
      private_key_pem: pem,
      public_jwk: Map.merge(public_jwk, %{"kid" => kid, "use" => "sig", "alg" => @alg})
    }
  end

  defp from_private_key(_other, _pem), do: :error

  # RFC 7638: the SHA-256 of the required members, in lexicographic order, without whitespace
  defp thumbprint(%{"crv" => crv, "kty" => kty, "x" => x, "y" => y}) do
    ~s({"crv":"#{crv}","kty":"#{kty}","x":"#{x}","y":"#{y}"})
    |> then(&:crypto.hash(:sha256, &1))
    |> base64url()
  end

  defp base64url(binary), do: Base.url_encode64(binary, padding: false)

  defimpl Inspect do
    def inspect(%{kid: kid}, _opts), do: "#Systems.Account.Auth.SigningKey<kid: #{kid}>"
  end
end
