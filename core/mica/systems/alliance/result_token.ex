defmodule Systems.Alliance.ResultToken do
  @moduledoc """
  Checks a result token an Alliance sent back (contract §4.1), in the contract's order:

  1. the header: `ES256` or `RS256`, `typ` `questionnaire-result+jwt`, a `kid`; keys are
     never taken from the token (`jku`, `x5u`, `jwk` and `x5c` are ignored);
  2. the signature, against the result keys of the Alliance whose issuer is `iss`;
  3. `aud` is Next's issuer and `exp` hasn't passed (30 seconds of clock skew);
  4. `launch` is a launch Next issued to this Alliance for this questionnaire, and `sub` is
     the one the Alliance's sign-in gives the launch's user (`Alliance.Public.sub/2`): Next
     doesn't keep it with the launch;
  5. `status` is one the contract knows.

  Whether the result is new (`jti`, launch and status) is up to `Alliance.Public`.
  """

  import Ecto.Query, warn: false

  alias Mica.Repo
  alias Systems.Alliance

  @algorithms ["ES256", "RS256"]
  @typ "questionnaire-result+jwt"
  @skew_seconds 30
  # Far above any generated ID, and below what the unique index on `jti` can hold
  @max_jti_bytes 1024

  def skew_seconds, do: @skew_seconds

  @type result :: %{
          alliance: Alliance.Model.t(),
          launch: Alliance.LaunchModel.t(),
          status: atom(),
          reason: String.t() | nil,
          jti: String.t(),
          expires_at: DateTime.t()
        }

  @spec verify(String.t(), String.t()) :: {:ok, result()} | {:error, atom()}
  def verify(token, issuer) when is_binary(token) and is_binary(issuer) do
    with {:ok, header, claims} <- peek(token),
         {:ok, kid} <- check_header(header),
         {:ok, alliance} <- alliance(claims),
         {:ok, jwk} <- key(alliance, kid),
         :ok <- check_signature(token, jwk),
         {:ok, expires_at} <- check_audience_and_expiry(claims, issuer),
         {:ok, launch} <- launch(claims, alliance),
         {:ok, status} <- status(claims),
         {:ok, jti} <- jti(claims) do
      {:ok,
       %{
         alliance: alliance,
         launch: launch,
         status: status,
         reason: reason(claims),
         jti: jti,
         expires_at: expires_at
       }}
    end
  end

  defp peek(token) do
    with [header, payload, _signature] <- String.split(token, "."),
         {:ok, header} <- decode_part(header),
         {:ok, claims} <- decode_part(payload) do
      {:ok, header, claims}
    else
      _ -> {:error, :malformed}
    end
  end

  defp decode_part(part) do
    with {:ok, json} <- Base.url_decode64(part, padding: false),
         {:ok, %{} = map} <- Jason.decode(json) do
      {:ok, map}
    else
      _ -> :error
    end
  end

  defp check_header(%{"alg" => alg, "typ" => @typ, "kid" => kid})
       when alg in @algorithms and is_binary(kid),
       do: {:ok, kid}

  defp check_header(_header), do: {:error, :header}

  defp alliance(%{"iss" => issuer}) when is_binary(issuer) do
    case Repo.get_by(Alliance.Model, issuer: issuer) do
      %Alliance.Model{} = alliance -> {:ok, alliance}
      nil -> {:error, :unknown_issuer}
    end
  end

  defp alliance(_claims), do: {:error, :unknown_issuer}

  defp key(alliance, kid) do
    case Alliance.KeySet.key(alliance, kid) do
      {:ok, jwk} -> {:ok, jwk}
      :error -> {:error, :unknown_key}
    end
  end

  defp check_signature(token, jwk) do
    case Assent.JWTAdapter.AssentJWT.verify(token, jwk, json_library: Jason) do
      {:ok, %{verified?: true}} -> :ok
      _ -> {:error, :signature}
    end
  end

  # `aud` is a string or a list of strings, and `exp` any number (RFC 7519 §4.1.3, §2)
  defp check_audience_and_expiry(%{"aud" => audience, "exp" => exp}, issuer)
       when is_number(exp) do
    cond do
      not audience?(audience, issuer) -> {:error, :audience}
      exp + @skew_seconds > System.os_time(:second) -> expires_at(exp)
      true -> {:error, :expired}
    end
  end

  defp check_audience_and_expiry(_claims, _issuer), do: {:error, :malformed}

  # An `exp` past what a DateTime holds (the year 9999) is no expiry Next can store
  defp expires_at(exp) do
    case DateTime.from_unix(trunc(exp)) do
      {:ok, expires_at} -> {:ok, expires_at}
      {:error, _reason} -> {:error, :malformed}
    end
  end

  defp audience?(issuer, issuer), do: true
  defp audience?(audience, issuer) when is_list(audience), do: issuer in audience
  defp audience?(_audience, _issuer), do: false

  defp launch(
         %{"launch" => jti, "sub" => sub, "questionnaire_id" => questionnaire_id},
         %Alliance.Model{id: alliance_id} = alliance
       )
       when is_binary(jti) do
    with %Alliance.LaunchModel{
           alliance_id: ^alliance_id,
           user_id: user_id,
           questionnaire_id: ^questionnaire_id
         } = launch <- Repo.get_by(Alliance.LaunchModel, jti: jti),
         {:ok, ^sub} <- Alliance.Public.sub(user_id, alliance) do
      {:ok, launch}
    else
      _ -> {:error, :unknown_launch}
    end
  end

  defp launch(_claims, _alliance), do: {:error, :unknown_launch}

  defp status(%{"status" => status}) when is_binary(status) do
    case Enum.find(Alliance.ResultModel.statuses(), &(Atom.to_string(&1) == status)) do
      nil -> {:error, :status}
      status -> {:ok, status}
    end
  end

  defp status(_claims), do: {:error, :status}

  defp jti(%{"jti" => jti})
       when is_binary(jti) and jti != "" and byte_size(jti) <= @max_jti_bytes,
       do: {:ok, jti}

  defp jti(_claims), do: {:error, :malformed}

  defp reason(%{"reason" => reason}) when is_binary(reason), do: reason
  defp reason(_claims), do: nil
end
