defmodule Next.Systems.Announcement.Public do
  @moduledoc """
  Create, change and read announcements and their recipients.

  A recipient row (`Next.Systems.Announcement.RecipientModel`) records that one user
  received an announcement and when they read it. Only users with a recipient
  row may open a published announcement (`get_received/2`).
  """
  import Ecto.Query, warn: false
  import Next.Systems.Announcement.Queries

  alias Mica.Repo
  alias Ecto.Multi
  alias Frameworks.Signal
  alias Systems.Account.User
  alias Systems.Admin
  alias Next.Systems.Announcement
  alias Next.Systems.Announcement.NextActions.ReadAnnouncement
  alias Systems.Email
  alias Systems.License
  alias Systems.NextAction

  @doc """
  Creates an announcement by `author`: a draft, with the fields in `attrs` and
  the defaults for the rest (no text yet, normal priority, all creators).
  """
  def create_announcement(%User{id: author_id}, attrs \\ %{}) do
    %Announcement.Model{author_id: author_id}
    |> Announcement.Model.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Creates a draft by `author` with the kind, title, summary, body and priority
  of `original` (`Next.Systems.Announcement.Model.copy/1`), for an audience
  chosen anew. The original stays as it is.
  """
  def copy_announcement(%User{id: author_id}, %Announcement.Model{} = original) do
    original
    |> Announcement.Model.copy()
    |> Map.put(:author_id, author_id)
    |> Repo.insert()
  end

  @doc """
  Changes an announcement and dispatches `{:announcement, :updated}`, so the
  pages that show it refresh. A published announcement's changes show to its
  recipients at once: nothing is sent again, the recipients keep their read
  status, and a new priority moves their unread To-dos.

  Its audience can change too, and its recipients follow: people who come into it
  get a recipient row and a To-do; people who leave it lose their unread
  To-do and, unless they read it, their recipient row. An audience without
  anyone in it is refused with the error on its field
  (`Next.Systems.Announcement.Model.validate_audience/2`).

  `announcement` is the copy the change was made on, such as the one a form
  opened. Returns `{:error, :changed_since_loaded}` when the announcement was
  saved since that copy was loaded, so two forms can't undo each other's
  changes, and `{:error, :already_published}` when the copy was loaded before
  it was published. The row is locked and checked in the same transaction as
  the update.
  """
  def update_announcement(%Announcement.Model{id: id} = loaded, attrs) do
    Multi.new()
    |> Multi.run(:current, fn _repo, _ -> lock_announcement(id) end)
    |> Multi.run(:changeset, fn _repo, %{current: current} ->
      change_announcement(current, loaded, attrs)
    end)
    |> Multi.update(:announcement, fn %{changeset: changeset} -> changeset end)
    |> Multi.run(:to_dos, fn _repo, %{current: current, announcement: announcement} ->
      {:ok, reprioritize_to_dos(current, announcement)}
    end)
    |> Multi.run(:recipients, fn _repo, %{changeset: changeset, announcement: announcement} ->
      {:ok, sync_recipients(changeset, announcement)}
    end)
    |> Repo.commit()
    |> case do
      {:ok, %{changeset: %{changes: changes}, announcement: announcement}}
      when changes == %{} ->
        {:ok, announcement}

      {:ok, %{announcement: announcement}} ->
        Signal.Public.dispatch!({:announcement, :updated}, %{announcement: announcement})
        {:ok, announcement}

      {:error, _operation, reason, _changes} ->
        {:error, reason}
    end
  end

  defp reprioritize_to_dos(%{priority: priority}, %{priority: priority}), do: 0

  defp reprioritize_to_dos(_current, %Announcement.Model{published_at: nil}), do: 0

  defp reprioritize_to_dos(_current, %Announcement.Model{id: id} = announcement) do
    NextAction.Public.update_priority(ReadAnnouncement,
      key: ReadAnnouncement.key(id),
      priority: ReadAnnouncement.priority(announcement)
    )
  end

  defp lock_announcement(id) do
    announcement_query()
    |> where([announcement: a], a.id == ^id)
    |> lock("FOR UPDATE")
    |> Repo.one()
    |> case do
      %Announcement.Model{} = announcement -> {:ok, announcement}
      nil -> {:error, :already_published}
    end
  end

  defp change_announcement(
         %Announcement.Model{published_at: %DateTime{}},
         %Announcement.Model{published_at: nil},
         _attrs
       ) do
    {:error, :already_published}
  end

  defp change_announcement(%Announcement.Model{} = current, %Announcement.Model{} = loaded, attrs) do
    if changed_since_loaded?(current, loaded) do
      {:error, :changed_since_loaded}
    else
      current
      |> Announcement.Model.changeset(attrs)
      |> validate_published_audience()
      |> then(&{:ok, &1})
    end
  end

  # The fields a save can change are compared: `updated_at` only counts
  # whole seconds, so two saves within a second would look the same.
  defp changed_since_loaded?(%Announcement.Model{} = current, %Announcement.Model{} = loaded) do
    fields = Announcement.Model.fields()
    Map.take(current, fields) != Map.take(loaded, fields)
  end

  # A draft may have nobody in its audience until it is published; a
  # published announcement keeps at least one recipient.
  defp validate_published_audience(%Ecto.Changeset{data: %{published_at: nil}} = changeset),
    do: changeset

  defp validate_published_audience(%Ecto.Changeset{} = changeset) do
    if audience_changed?(changeset) do
      count = changeset |> Ecto.Changeset.apply_changes() |> list_audience_ids() |> length()
      Announcement.Model.validate_audience(changeset, count)
    else
      changeset
    end
  end

  defp audience_changed?(%Ecto.Changeset{changes: changes}),
    do: Enum.any?(Announcement.Model.audience_fields(), &Map.has_key?(changes, &1))

  # The recipients of a published announcement follow its audience: who
  # comes in gets a recipient row and a To-do, who leaves loses the unread
  # To-do and an unread recipient row. A read recipient row stays as history.
  defp sync_recipients(%Ecto.Changeset{data: %{published_at: nil}}, _announcement), do: 0

  defp sync_recipients(%Ecto.Changeset{} = changeset, %Announcement.Model{id: id} = announcement) do
    if audience_changed?(changeset) do
      old_ids = stored_recipient_ids(id)
      new_ids = list_audience_ids(announcement)
      store_recipient_ids(id, new_ids)

      announcement = %{announcement | recipient_ids: new_ids}
      added = insert_recipients(announcement)
      create_to_dos(announcement, added)
      remove_recipients(announcement, old_ids -- new_ids)
      length(added)
    else
      0
    end
  end

  defp stored_recipient_ids(id) do
    announcement_query()
    |> where([announcement: a], a.id == ^id)
    |> select([announcement: a], a.recipient_ids)
    |> Repo.one!()
  end

  defp store_recipient_ids(id, recipient_ids) do
    announcement_query()
    |> where([announcement: a], a.id == ^id)
    |> Repo.update_all(set: [recipient_ids: recipient_ids])
  end

  defp remove_recipients(_announcement, []), do: :ok

  defp remove_recipients(%Announcement.Model{id: id} = announcement, user_ids) do
    recipient_query(announcement)
    |> where([recipient: r], r.user_id in ^user_ids and is_nil(r.read_at))
    |> Repo.delete_all()

    for user <- Repo.all(from(u in User, where: u.id in ^user_ids)) do
      NextAction.Public.clear_next_action(user, ReadAnnouncement, key: ReadAnnouncement.key(id))
    end

    :ok
  end

  def get_announcement!(id, preload \\ []) do
    announcement_query()
    |> Repo.get!(id)
    |> Repo.preload(preload)
  end

  def get_announcement(id, preload \\ []) do
    announcement_query()
    |> Repo.get(id)
    |> Repo.preload(preload)
  end

  @doc """
  The published announcements `user` received, as recipient rows with the announcement
  preloaded, newest publication first. `limit: n` returns only the `n` newest.
  """
  def list_received(%User{} = user, opts \\ []) do
    received_query(user)
    |> limit_to(Keyword.get(opts, :limit))
    |> preload([announcement: a], announcement: a)
    |> Repo.all()
  end

  defp limit_to(query, nil), do: query
  defp limit_to(query, limit), do: limit(query, ^limit)

  @doc """
  The recipient row of `user` for the announcement with `announcement_id`, with
  the announcement preloaded, or `nil` when the user did not receive it or it
  is not published.
  """
  def get_received(%User{} = user, announcement_id) do
    received_query(user)
    |> where([announcement: a], a.id == ^announcement_id)
    |> preload([announcement: a], announcement: a)
    |> Repo.one()
  end

  @doc "All announcements, newest first."
  def list_announcements(preload \\ []) do
    announcement_query()
    |> order_by([announcement: a], desc: a.inserted_at, desc: a.id)
    |> Repo.all()
    |> Repo.preload(preload)
  end

  @doc """
  Deletes the announcements `author` wrote, with their recipients and the
  To-dos of the unread ones. Writers can't delete announcements; the E2E
  fixtures use it to remove what the E2E admin wrote on earlier runs.
  """
  def delete_authored_by(%User{id: author_id}) do
    ids =
      from(a in Announcement.Model, where: a.author_id == ^author_id, select: a.id)
      |> Repo.all()

    for id <- ids do
      NextAction.Public.clear_next_action_for_all(ReadAnnouncement, key: ReadAnnouncement.key(id))
    end

    Repo.delete_all(from(a in Announcement.Model, where: a.id in ^ids))
  end

  @doc """
  The filters that narrow the group audience of an announcement: one per
  license (`Systems.License.Public.licenses/0`, so Pay-in only behind its
  flag). The group is always creators; these come on top, combined with AND.
  """
  def audience_filters, do: License.Public.licenses()

  @doc """
  The ids of the users the audience of `announcement` reaches today, always
  creators with a confirmed account:

  - `:group`: every creator that has every license in `audience_filters`.
    Filters other than `audience_filters/0` are ignored.
  - `:people`: the users in `audience_user_ids`, in that order, without the
    ones who are no longer a confirmed creator or whose account is gone.
  """
  def list_audience_ids(%Announcement.Model{audience: :group, audience_filters: filters}) do
    available = audience_filters()
    filters = [:creator | Enum.filter(filters, &(&1 in available))]

    Admin.Public.list_matching_users(filters, nil)
    |> Enum.filter(&confirmed?/1)
    |> Enum.map(fn %User{id: id} -> id end)
  end

  def list_audience_ids(%Announcement.Model{audience: :people, audience_user_ids: user_ids}) do
    user_ids
    |> list_audience_people()
    |> Enum.map(fn %User{id: id} -> id end)
  end

  defp confirmed?(%User{confirmed_at: confirmed_at}), do: confirmed_at != nil

  @doc """
  The users of `user_ids` an announcement can be sent to (confirmed
  creators), in the order of `user_ids`, with their profile preloaded.
  """
  def list_audience_people(user_ids) do
    users =
      audience_people_query()
      |> where([u], u.id in ^user_ids)
      |> Repo.all()
      |> Map.new(&{&1.id, &1})

    user_ids
    |> Enum.uniq()
    |> Enum.flat_map(fn id -> users |> Map.get(id) |> List.wrap() end)
  end

  @doc """
  The confirmed creator whose email is exactly `email`, with their profile
  preloaded, or `nil`: who an admin can add to the people an announcement
  goes to (`Systems.Account.PeopleEditorComponent`'s `find_user`).
  """
  def get_audience_person_by_email(email) when is_binary(email) do
    audience_people_query()
    |> where([u], u.email == ^String.trim(email))
    |> Repo.one()
  end

  defp audience_people_query do
    from(u in User,
      where: u.creator == true and not is_nil(u.confirmed_at),
      preload: [:profile]
    )
  end

  @doc """
  Publishes an unpublished announcement to its audience
  (`list_audience_ids/1`), as last saved. The audience is resolved here,
  once, and stored on the announcement; a job then gives every recipient a
  recipient row and a To-do (`deliver_announcement/1`). Publishing sends no
  email (`send_email/1`).

  `announcement` is the copy the page saved last. The row is locked and
  checked in the same transaction as the publication: returns
  `{:error, :changed_since_loaded}` when it was saved since that copy, so
  what is published is what the page shows.

  Returns `{:error, changeset}` with an error on each field Publish needs and
  doesn't have (`Next.Systems.Announcement.Model.publish_changeset/2`): an
  empty title, summary or body, or nobody in the audience. Returns
  `{:error, :already_published}` when it was published before.
  """
  def publish_announcement(%Announcement.Model{id: id} = loaded) do
    Multi.new()
    |> Multi.run(:current, fn _repo, _ -> lock_announcement(id) end)
    |> Multi.run(:recipient_ids, fn _repo, %{current: current} ->
      publishable(current, loaded)
    end)
    |> Multi.run(:announcement, fn _repo, %{recipient_ids: recipient_ids} ->
      fix_audience(id, recipient_ids)
    end)
    |> Multi.run(:job, fn _repo, _ ->
      %{"announcement_id" => id}
      |> Announcement.DeliverJob.new()
      |> Oban.insert()
    end)
    |> Repo.commit()
    |> case do
      {:ok, %{announcement: announcement}} -> {:ok, announcement}
      {:error, _operation, reason, _changes} -> {:error, reason}
    end
  end

  defp publishable(%Announcement.Model{published_at: %DateTime{}}, _loaded),
    do: {:error, :already_published}

  defp publishable(_current, %Announcement.Model{published_at: %DateTime{}}),
    do: {:error, :already_published}

  defp publishable(%Announcement.Model{} = current, %Announcement.Model{} = loaded) do
    if changed_since_loaded?(current, loaded) do
      {:error, :changed_since_loaded}
    else
      recipient_ids = list_audience_ids(current)

      case Announcement.Model.publish_changeset(current, length(recipient_ids)) do
        %Ecto.Changeset{valid?: true} -> {:ok, recipient_ids}
        changeset -> {:error, changeset}
      end
    end
  end

  defp fix_audience(id, recipient_ids) do
    published_at = DateTime.utc_now() |> DateTime.truncate(:second)
    updated_at = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    announcement_query()
    |> where([announcement: a], a.id == ^id and is_nil(a.published_at))
    |> select([announcement: a], a)
    |> Repo.update_all(
      set: [published_at: published_at, recipient_ids: recipient_ids, updated_at: updated_at]
    )
    |> case do
      {1, [announcement]} -> {:ok, %{announcement | recipient_ids: recipient_ids}}
      {0, _} -> {:error, :already_published}
    end
  end

  @doc """
  The number of recipients each published announcement was published to, as
  a map from announcement id to count. Unpublished announcements count 0.
  """
  def count_audiences(announcements) do
    ids = Enum.map(announcements, fn %Announcement.Model{id: id} -> id end)

    announcement_query()
    |> where([announcement: a], a.id in ^ids)
    |> select([announcement: a], {a.id, fragment("cardinality(?)", a.recipient_ids)})
    |> Repo.all()
    |> Map.new()
  end

  @doc """
  Gives every recipient of a published announcement a recipient row and a
  To-do, with one insert for the rows and batched inserts for the To-dos.
  Recipients who already have a row are skipped, so running it again adds
  nothing. Users deleted since publication are left out. Returns
  `{:ok, count}` with the number of recipients added.

  The announcement is read with a share lock in the same transaction, so a
  priority change (`update_announcement/2`) waits for the To-dos and then
  moves them, or comes first and they get the new priority.
  """
  def deliver_announcement(announcement_id) do
    Multi.new()
    |> Multi.run(:announcement, fn _repo, _ -> {:ok, lock_for_delivery(announcement_id)} end)
    |> Multi.run(:user_ids, fn
      _repo, %{announcement: %Announcement.Model{published_at: %DateTime{}} = announcement} ->
        {:ok, insert_recipients(announcement)}

      _repo, _ ->
        {:ok, []}
    end)
    |> Multi.run(:next_actions, fn _repo, %{announcement: announcement, user_ids: user_ids} ->
      {:ok, create_to_dos(announcement, user_ids)}
    end)
    |> Repo.commit()
    |> case do
      {:ok, %{user_ids: user_ids}} -> {:ok, length(user_ids)}
      {:error, _operation, reason, _changes} -> {:error, reason}
    end
  end

  defp lock_for_delivery(announcement_id) do
    announcement_query()
    |> where([announcement: a], a.id == ^announcement_id)
    |> select_merge([announcement: a], %{recipient_ids: a.recipient_ids})
    |> lock("FOR SHARE")
    |> Repo.one()
  end

  defp create_to_dos(_announcement, []), do: 0

  defp create_to_dos(%Announcement.Model{id: id} = announcement, user_ids) do
    NextAction.Public.create_next_actions(user_ids, ReadAnnouncement,
      key: ReadAnnouncement.key(id),
      params: ReadAnnouncement.params(id),
      priority: ReadAnnouncement.priority(announcement)
    )
  end

  @email_batch_size 500

  @doc """
  Emails a published announcement, with its current title and body
  (`Next.Systems.Announcement.EmailTemplate`), to its recipients whose
  account still exists, in batches, and records when and to how many on the
  announcement (`last_emailed_at`, `last_emailed_count`). It can be sent
  again, such as after a big change; each time emails everyone once.
  Returns the announcement with the new record, or
  `{:error, :not_published}` for a draft.
  """
  def send_email(%Announcement.Model{id: id}) do
    Multi.new()
    |> Multi.run(:announcement, fn _repo, _ -> lock_published(id) end)
    |> Multi.run(:count, fn _repo, %{announcement: announcement} -> queue_emails(announcement) end)
    |> Multi.update(:emailed, fn %{announcement: announcement, count: count} ->
      Ecto.Changeset.change(announcement,
        last_emailed_at: DateTime.utc_now() |> DateTime.truncate(:second),
        last_emailed_count: count
      )
    end)
    |> Repo.commit()
    |> case do
      {:ok, %{emailed: announcement}} -> {:ok, announcement}
      {:error, _operation, reason, _changes} -> {:error, reason}
    end
  end

  defp lock_published(id) do
    announcement_query()
    |> where([announcement: a], a.id == ^id and not is_nil(a.published_at))
    |> select_merge([announcement: a], %{recipient_ids: a.recipient_ids})
    |> lock("FOR UPDATE")
    |> Repo.one()
    |> case do
      %Announcement.Model{} = announcement -> {:ok, announcement}
      nil -> {:error, :not_published}
    end
  end

  defp queue_emails(%Announcement.Model{recipient_ids: user_ids} = announcement) do
    email = Announcement.EmailTemplate.email(announcement)

    from(u in User, where: u.id in ^user_ids, order_by: u.id, select: u.email)
    |> Repo.all()
    |> Enum.chunk_every(@email_batch_size)
    |> Enum.reduce_while({:ok, 0}, fn to, {:ok, count} ->
      case Email.Public.deliver_later!(%{email | to: to}) do
        {:ok, _job} -> {:cont, {:ok, count + length(to)}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  defp insert_recipients(%Announcement.Model{id: id, recipient_ids: recipient_ids}) do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    users =
      from(u in User,
        where: u.id in ^recipient_ids,
        select: %{
          announcement_id: type(^id, :id),
          user_id: u.id,
          inserted_at: type(^now, :naive_datetime),
          updated_at: type(^now, :naive_datetime)
        }
      )

    {_count, rows} =
      Repo.insert_all(Announcement.RecipientModel, users,
        on_conflict: :nothing,
        conflict_target: [:announcement_id, :user_id],
        returning: [:user_id]
      )

    Enum.map(rows, fn %{user_id: user_id} -> user_id end)
  end

  @doc """
  Marks the announcement read for the recipient and clears its To-do.
  `read_at` is set only once and keeps the time of the first opening. The
  To-do is cleared on every call, so one that is left or comes back after
  the first opening goes too. Returns the recipient with `read_at` set.
  """
  def mark_read(%Announcement.RecipientModel{} = recipient) do
    recipient = stamp_read_at(recipient)
    clear_to_do(recipient)
    recipient
  end

  defp stamp_read_at(%Announcement.RecipientModel{id: id, read_at: nil} = recipient) do
    read_at = DateTime.utc_now() |> DateTime.truncate(:second)
    updated_at = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    recipient_query()
    |> where([recipient: r], r.id == ^id and is_nil(r.read_at))
    |> Repo.update_all(set: [read_at: read_at, updated_at: updated_at])
    |> case do
      {1, _} -> %{recipient | read_at: read_at}
      {0, _} -> %{recipient | read_at: Repo.reload!(recipient).read_at}
    end
  end

  defp stamp_read_at(%Announcement.RecipientModel{} = recipient), do: recipient

  defp clear_to_do(%Announcement.RecipientModel{announcement_id: announcement_id} = recipient) do
    %{user: user} = Repo.preload(recipient, :user)

    NextAction.Public.clear_next_action(user, ReadAnnouncement,
      key: ReadAnnouncement.key(announcement_id)
    )
  end

  @doc "The recipient rows of `announcement`."
  def list_recipients(%Announcement.Model{} = announcement, preload \\ []) do
    recipient_query(announcement)
    |> order_by([recipient: r], asc: r.id)
    |> Repo.all()
    |> Repo.preload(preload)
  end
end
