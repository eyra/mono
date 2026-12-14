defmodule Systems.Content.Public do
  use Mica, :public
  import Ecto.Query, warn: false

  alias Mica.Repo
  alias Ecto.Multi

  alias Frameworks.Signal

  alias Systems.Content
  alias Systems.Content.TextItemModel, as: TextItem
  alias Systems.Content.TextBundleModel, as: TextBundle

  def prepare_file(name, ref) do
    %Content.FileModel{}
    |> Content.FileModel.changeset(%{name: name, ref: ref})
  end

  def prepare_page(body, auth_node) do
    %Content.PageModel{}
    |> Content.PageModel.changeset(%{body: body})
    |> Ecto.Changeset.put_assoc(:auth_node, auth_node)
  end

  def prepare_repository(attrs) do
    %Content.RepositoryModel{}
    |> Content.RepositoryModel.changeset(attrs)
    |> Content.RepositoryModel.validate()
  end

  def update_repository(repository, attrs) do
    repository =
      Content.RepositoryModel.changeset(repository, attrs)
      |> Content.RepositoryModel.validate()

    Multi.new()
    |> Multi.update(:content_repository, repository)
    |> Signal.Public.multi_dispatch({:content_repository, :update})
    |> Repo.commit()
  end

  def store(path, original_filename) do
    Content.Private.get_backend().store(path, original_filename)
  end

  def get_public_url(id) do
    Content.Private.get_backend().get_public_url(id)
  end

  @doc """
  Removes the file behind a public URL of our own content backend; a URL from
  outside (such as an identity provider's avatar) is left alone.
  """
  def remove(url) when is_binary(url) do
    if stored_url?(url) do
      case Content.Private.get_backend() do
        Content.S3 -> Content.S3.remove(Path.basename(URI.parse(url).path))
        backend -> backend.remove(get_local_path(url))
      end
    end

    :ok
  end

  @doc """
  Resolves a public URL back to the file on disk, or nil when the content is not
  readable from this node.
  """
  def get_local_path(url) when is_binary(url) do
    get_local_path(Content.Private.get_backend(), URI.parse(url).path)
  end

  defp get_local_path(Content.LocalFS, path) when is_binary(path) do
    if String.starts_with?(path, Content.LocalFS.public_path() <> "/") do
      Path.join(Content.LocalFS.get_root_path(), Path.basename(path))
    end
  end

  defp get_local_path(_backend, _path), do: nil

  @doc """
  True when `url` points at content stored through our own content backend.
  Anything else is a URL from outside and must not be fetched by the server.
  """
  def stored_url?(url) when is_binary(url) do
    case Content.Private.get_backend() do
      Content.S3 -> Content.S3.stored_url?(url)
      _backend -> get_local_path(url) != nil
    end
  end

  def get_text_item!(id, preload \\ []) do
    from(t in TextItem, preload: ^preload)
    |> Repo.get!(id)
  end

  def get_text_bundle!(id, preload \\ []) do
    from(t in TextBundle, preload: ^preload)
    |> Repo.get!(id)
  end

  def create_text_item!(%{} = attrs, bundle) do
    %TextItem{}
    |> TextItem.change(attrs)
    |> Ecto.Changeset.put_assoc(:bundle, bundle)
    |> Repo.insert!()
  end

  def create_text_bundle!() do
    %TextBundle{}
    |> TextBundle.change(%{})
    |> Repo.insert!()
  end

  def create_text_bundle([_ | _] = items) do
    Multi.new()
    |> Multi.run(:bundle, fn _, _ ->
      {
        :ok,
        create_text_bundle!()
      }
    end)
    |> Multi.run(:items, fn _, %{bundle: bundle} ->
      {
        :ok,
        items
        |> Enum.map(&translate_item(&1))
        |> Enum.map(&create_text_item!(&1, bundle))
      }
    end)
    |> Repo.commit()
  end

  defp translate_item({locale, text}), do: %{locale: Atom.to_string(locale), text: text}

  defp translate_item({locale, single, plural}),
    do: %{locale: Atom.to_string(locale), text: single, text_plural: plural}
end

defimpl Mica.Persister, for: Systems.Content.PageModel do
  def save(_page, changeset) do
    case Frameworks.Utility.EctoHelper.update_and_dispatch(changeset, :content_page) do
      {:ok, %{content_page: content_page}} -> {:ok, content_page}
      _ -> {:error, changeset}
    end
  end
end
