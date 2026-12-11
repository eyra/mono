defmodule Next.Systems.Announcement.Model do
  @moduledoc """
  An announcement written by a system admin for a group of creators or for
  specific people. The body is the HTML of the rich-text editor (Trix), stored
  cleaned (`Frameworks.Pixel.RichText.clean/1`).

  A draft is saved as it is typed, so its title, summary and body may be
  empty (`""`); publishing requires them (`publish_changeset/2`), and once it
  is published a save may not empty them.

  The audience is what the admin chose: `audience` is `:group` for creators,
  narrowed by `audience_filters` (licenses, `Next.Systems.Announcement.Public.audience_filters/0`),
  or `:people` for the creators in `audience_user_ids`. A draft keeps it, so it
  opens again with the same group or list. It stays editable once published.

  `recipient_ids` is who it reaches: resolved from the audience when it is
  published (`Next.Systems.Announcement.Public.publish_announcement/1`) and
  again each time a published announcement's audience changes
  (`Next.Systems.Announcement.Public.update_announcement/2`). It can be long,
  so reads leave it out unless they select it.

  `last_emailed_at` and `last_emailed_count` say when the announcement was
  last emailed to its recipients, and to how many
  (`Next.Systems.Announcement.Public.send_email/1`).
  """
  use Ecto.Schema
  use Frameworks.Utility.Schema

  import Ecto.Changeset
  use Gettext, backend: MicaWeb.Gettext

  alias Frameworks.Pixel.RichText
  alias Systems.Account.User
  alias Systems.License
  alias Next.Systems.Announcement

  @kinds ~w(release_notes)a
  @priorities ~w(normal high)a
  @audiences ~w(group people)a

  schema "announcement" do
    field(:kind, Ecto.Enum, values: @kinds, default: :release_notes)
    field(:title, :string, default: "")
    field(:summary, :string, default: "")
    field(:body, :string, default: "")
    field(:priority, Ecto.Enum, values: @priorities, default: :normal)
    field(:published_at, :utc_datetime)
    field(:recipient_ids, {:array, :id}, default: [], load_in_query: false)
    field(:audience, Ecto.Enum, values: @audiences, default: :group)
    field(:audience_filters, {:array, Ecto.Enum}, values: License.Model.licenses(), default: [])
    field(:audience_user_ids, {:array, :id}, default: [])
    field(:last_emailed_at, :utc_datetime)
    field(:last_emailed_count, :integer)

    belongs_to(:author, User)
    has_many(:recipients, Announcement.RecipientModel, foreign_key: :announcement_id)

    timestamps()
  end

  @text_fields ~w(kind title summary body priority)a
  @required_text ~w(title summary body)a
  @audience_fields ~w(audience audience_filters audience_user_ids)a
  @fields @text_fields ++ @audience_fields

  def kinds, do: @kinds
  def priorities, do: @priorities
  def audiences, do: @audiences

  @doc "The fields a save can change."
  def fields, do: @fields

  @doc "The fields that make up the audience."
  def audience_fields, do: @audience_fields

  @doc """
  A new, unsaved announcement with the kind, title, summary, body and priority
  of `announcement`, and nothing else: no author, audience, publication or email.
  """
  def copy(%__MODULE__{} = announcement),
    do: struct(__MODULE__, Map.take(announcement, @text_fields))

  @doc """
  The changes of a save. Empty text is kept as `""` in a draft; a published
  announcement requires its title, summary and body.
  """
  def changeset(announcement, attrs) do
    announcement
    |> cast(attrs, @fields, empty_values: [])
    |> update_change(:title, &(&1 || ""))
    |> update_change(:summary, &(&1 || ""))
    |> RichText.clean_change(:body)
    |> update_change(:body, &blank_without_text/1)
    |> validate_required([:kind, :priority, :audience])
    |> validate_length(:title, max: 255)
    |> validate_text_when_published()
    |> check_constraint(:kind, name: :kind_must_be_valid)
    |> check_constraint(:priority, name: :priority_must_be_valid)
    |> check_constraint(:audience, name: :audience_must_be_valid)
  end

  defp validate_text_when_published(%Ecto.Changeset{data: %{published_at: nil}} = changeset),
    do: changeset

  defp validate_text_when_published(changeset), do: validate_text(changeset)

  @doc """
  The checks of Publish on `announcement` as saved: a title, summary and body,
  and someone in the audience (`recipient_count`). Each error is on its field:
  `:audience_user_ids` for specific people without anyone, `:audience` for a
  group without anyone in it.
  """
  def publish_changeset(%__MODULE__{} = announcement, recipient_count) do
    announcement
    |> change()
    |> validate_text()
    |> validate_audience(recipient_count)
    |> Map.put(:action, :validate)
  end

  defp validate_text(changeset) do
    Enum.reduce(@required_text, changeset, fn field, changeset ->
      if blank?(get_field(changeset, field)),
        do: add_error(changeset, field, dgettext("eyra-announcement", "form.error.required")),
        else: changeset
    end)
  end

  defp blank?(text) when is_binary(text), do: String.trim(text) == ""
  defp blank?(_text), do: true

  @doc """
  Adds the error of an audience without anyone in it (`recipient_count` 0):
  on `:audience_user_ids` for specific people, on `:audience` for a group.
  """
  def validate_audience(changeset, recipient_count) when recipient_count > 0, do: changeset

  def validate_audience(changeset, _recipient_count) do
    case get_field(changeset, :audience) do
      :people ->
        add_error(
          changeset,
          :audience_user_ids,
          dgettext("eyra-announcement", "form.error.no_people")
        )

      :group ->
        add_error(changeset, :audience, dgettext("eyra-announcement", "form.error.empty_group"))
    end
  end

  # A body without visible text, such as one with only empty tags or an image,
  # counts as empty.
  defp blank_without_text(nil), do: ""

  defp blank_without_text(body) do
    if text?(body), do: body, else: ""
  end

  defp text?(html) do
    case Floki.parse_fragment(html) do
      {:ok, tree} -> tree |> Floki.text(style: false) |> String.trim() != ""
      {:error, _} -> false
    end
  end

  def preload_graph(:down), do: preload_graph([:author])
  def preload_graph(:author), do: [author: []]
end
