defmodule Systems.Alliance.Model do
  @moduledoc """
  An organisation's external platform that is also its members' sign-in: Next sends a
  participant there with a launch token it signed and gets a result back that the platform
  signed (`core/docs/architecture/panels/contract.md`, a "survey host").

  - `key`: the name a template's Library block knows the Alliance by
    (`Systems.Alliance.Public.library_item/3`), the same in every environment, such as
    `eyra-reference`. Without it, no block offers the Alliance. Unlike `name`, which is
    internal, it ties code to the row, so it is never renamed once a template uses it.
  - `identity_provider`: the sign-in method (`Systems.Account.Auth.Methods`) whose `sub` the
    platform knows its members by; Next launches only participants who signed in with it.
    It must be a configured provider with a satellite (a `sub` of its own); that it is the
    platform's own sign-in is up to whoever registers the Alliance.
  - `launch_url`: where Next sends a participant, one for all of the platform's questionnaires.
  - `audience`: the `aud` of a launch token, chosen by the platform.
  - `issuer`: the `iss` of the platform's result tokens.
  - `result_jwks_url` or `result_jwks`: the public keys that verify its results, published by
    the platform or given at its registration.

  A plain Alliance tool (a questionnaire link, such as Qualtrics) has no Alliance.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias Systems.Account
  alias Systems.Org

  @type t :: %__MODULE__{}

  schema "alliances" do
    field(:name, :string)
    field(:key, :string)
    field(:identity_provider, :string)
    field(:launch_url, :string)
    field(:audience, :string)
    field(:issuer, :string)
    field(:result_jwks_url, :string)
    field(:result_jwks, :map)
    belongs_to(:org, Org.NodeModel)

    timestamps()
  end

  @fields ~w(name key identity_provider launch_url audience issuer result_jwks_url result_jwks)a
  @required_fields ~w(name identity_provider launch_url audience issuer)a
  @string_fields ~w(name key identity_provider launch_url audience issuer result_jwks_url)a

  def changeset(alliance, attrs) do
    alliance
    |> cast(attrs, @fields)
    |> validate_required(@required_fields)
    |> validate_lengths()
    |> validate_identity_provider()
    |> validate_format(:key, ~r/^[a-z0-9]+(-[a-z0-9]+)*$/,
      message: "lowercase letters, digits and single dashes"
    )
    |> validate_url(:launch_url)
    |> validate_url(:result_jwks_url)
    |> validate_result_keys()
    |> unique_constraint(:issuer)
    |> unique_constraint(:audience)
    |> unique_constraint(:key)
  end

  defp validate_lengths(changeset) do
    Enum.reduce(@string_fields, changeset, &validate_length(&2, &1, max: 255))
  end

  defp validate_identity_provider(changeset) do
    providers = Enum.map(Account.Auth.Methods.satellite_providers(), &Atom.to_string/1)
    validate_inclusion(changeset, :identity_provider, providers)
  end

  defp validate_url(changeset, field) do
    schemes = schemes()

    validate_change(changeset, field, fn _, url ->
      if allowed_url?(url, schemes), do: [], else: [{field, "must be an https URL"}]
    end)
  end

  @doc "Whether `url` may be one of an Alliance's URLs: https, and http only where allowed."
  def allowed_url?(url) when is_binary(url), do: allowed_url?(url, schemes())

  defp allowed_url?(url, schemes) do
    case URI.new(url) do
      {:ok, %URI{scheme: scheme, host: host}} when is_binary(host) and host != "" ->
        scheme in schemes

      _ ->
        false
    end
  end

  # http only where config allows it: development and tests, never a deployment
  defp schemes do
    if Keyword.get(Mica.Env.get(__MODULE__, []), :allow_http, false),
      do: ["https", "http"],
      else: ["https"]
  end

  defp validate_result_keys(changeset) do
    case {get_field(changeset, :result_jwks_url), get_field(changeset, :result_jwks)} do
      {nil, nil} -> add_error(changeset, :result_jwks_url, "or result_jwks is required")
      {_url, nil} -> changeset
      {_url, %{"keys" => [_ | _]}} -> changeset
      {_url, _jwks} -> add_error(changeset, :result_jwks, "must be a JWK Set with keys")
    end
  end
end
