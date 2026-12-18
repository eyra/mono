defmodule Systems.Storage.EndpointModel do
  @fields ~w()a
  @required_fields @fields
  @special_fields ~w(builtin yoda aws azure)a

  use Ecto.Schema

  use Frameworks.Utility.Schema
  use Frameworks.Concept.Special, @special_fields

  import Ecto.Changeset
  use Gettext, backend: MicaWeb.Gettext

  alias Frameworks.Concept
  alias Frameworks.Pixel.Logo

  alias Systems.Storage
  alias Systems.Monitor

  schema "storage_endpoints" do
    belongs_to(:auth_node, Mica.Authorization.Node)

    belongs_to(:builtin, Storage.BuiltIn.EndpointModel, on_replace: :delete)
    belongs_to(:yoda, Storage.Yoda.EndpointModel, on_replace: :delete)
    belongs_to(:aws, Storage.AWS.EndpointModel, on_replace: :delete)
    belongs_to(:azure, Storage.Azure.EndpointModel, on_replace: :delete)

    timestamps()
  end

  @spec changeset(
          {map(), map()}
          | %{
              :__struct__ => atom() | %{:__changeset__ => map(), optional(any()) => any()},
              optional(atom()) => any()
            },
          :invalid | %{optional(:__struct__) => none(), optional(atom() | binary()) => any()}
        ) :: Ecto.Changeset.t()
  def changeset(endpoint, params) do
    endpoint
    |> cast(params, @fields)
  end

  def validate(changeset) do
    changeset
    |> validate_required(@required_fields)
  end

  def preload_graph(:down), do: @special_fields ++ [:auth_node]

  def auth_tree(%{auth_node: auth_node}), do: auth_node

  def file_count(%Storage.EndpointModel{} = endpoint) do
    Monitor.Public.event({endpoint, :files})
    |> Monitor.Public.sum()
  end

  # Last donation or Empty, from the same Monitor events as `file_count/1`.
  def updated_at(%Storage.EndpointModel{} = endpoint) do
    Monitor.Public.event({endpoint, :files})
    |> Monitor.Public.latest_inserted_at()
  end

  def ready?(endpoint) do
    if special = special(endpoint) do
      Concept.ContentModel.ready?(special)
    else
      false
    end
  end

  def asset_image_src(%Storage.EndpointModel{} = endpoint, type) do
    asset_image_src(special_field(endpoint), type)
  end

  def asset_image_src(:builtin, {:logo, type}), do: Logo.path(:next, type)
  def asset_image_src(special, {:logo, type}), do: Logo.path(:"#{special}", type)

  defimpl Frameworks.GreenLight.AuthorizationNode do
    def id(endpoint), do: endpoint.auth_node_id
  end

  defimpl Frameworks.Concept.ContentModel do
    alias Systems.Storage
    def form(_), do: Storage.EndpointForm
    def ready?(endpoint), do: Storage.EndpointModel.ready?(endpoint)
  end

  defimpl Frameworks.Concept.Leaf do
    use Gettext, backend: MicaWeb.Gettext

    alias Frameworks.Concept

    def resource_id(%{id: id}), do: "storage/endpoint/#{id}"
    def tag(_), do: dgettext("eyra-storage", "leaf.tag")

    def info(storage_endpoint, timezone) do
      case Storage.EndpointModel.updated_at(storage_endpoint) do
        nil ->
          []

        updated_at ->
          date =
            updated_at
            |> DateTime.from_naive!("Etc/UTC")
            |> MicaWeb.UI.Timestamp.convert(timezone)
            |> MicaWeb.UI.Timestamp.humanize(always_include_time: true, short_names: true)

          [dgettext("eyra-storage", "Updated at:") <> " " <> date]
      end
    end

    def status(%Storage.EndpointModel{} = endpoint) do
      endpoint
      |> Storage.EndpointModel.special()
      |> special_status()
    end

    defp special_status(%Storage.BuiltIn.EndpointModel{}),
      do: %Concept.Leaf.Status{value: :online}

    defp special_status(special) do
      sum =
        {special, :connected}
        |> Monitor.Public.event()
        |> Monitor.Public.sum()

      if sum <= 0 do
        %Concept.Leaf.Status{value: :concept}
      else
        %Concept.Leaf.Status{value: :online}
      end
    end
  end
end
