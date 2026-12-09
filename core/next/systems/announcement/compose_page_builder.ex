defmodule Next.Systems.Announcement.ComposePageBuilder do
  @moduledoc """
  View model of the page of an announcement for admins
  (`Next.Systems.Announcement.ComposePage`): the labels of the form and either
  the audience of a draft (a group of creators or specific people, and who
  that reaches) or, once published, what changes do and the Send email
  action with when it was last emailed.

  Assigns read: `announcement` (the one on the page; the page's model until
  the page has opened it), `audience` (`:group` or `:people`),
  `audience_filters` (from
  `Next.Systems.Announcement.Public.audience_filters/0`), `audience_user_ids`
  (the people added), `audience_error` (why Publish found nobody in the
  audience), `compose_notice` (`:already_published` or `:changed_since_loaded`
  after a refused save) and `timezone`. The audience assigns default to the
  announcement's own.

  Only system admins with the `announcements` flag on (`allowed?`) get the
  audience or `published`.
  """
  use Gettext, backend: MicaWeb.Gettext
  use Mica.FeatureFlags

  alias Next.Systems.Announcement
  alias Systems.Admin

  @default_timezone "Europe/Amsterdam"

  def view_model(%Announcement.Model{} = model, assigns) do
    announcement = Map.get(assigns, :announcement, model)
    allowed? = feature_enabled?(:announcements) and admin?(Map.get(assigns, :current_user))

    %{
      allowed?: allowed?,
      title: dgettext("eyra-announcement", "admin.title"),
      active_menu_item: :admin,
      heading: dgettext("eyra-announcement", "compose.title"),
      form: form_labels(),
      audience: audience(allowed? and not published?(announcement), announcement, assigns),
      published: published(allowed? and published?(announcement), announcement, assigns)
    }
  end

  defp admin?(nil), do: false
  defp admin?(user), do: Admin.Public.admin?(user)

  defp published?(%Announcement.Model{published_at: %DateTime{}}), do: true
  defp published?(_announcement), do: false

  defp form_labels do
    %{
      kind: dgettext("eyra-announcement", "form.kind.label"),
      title: dgettext("eyra-announcement", "form.title.label"),
      summary: dgettext("eyra-announcement", "form.summary.label"),
      body: dgettext("eyra-announcement", "form.body.label"),
      priority: dgettext("eyra-announcement", "form.priority.label"),
      priority_hint: dgettext("eyra-announcement", "form.priority.hint"),
      kinds: Enum.map(Announcement.Model.kinds(), &{&1, Announcement.Private.kind_label(&1)}),
      priorities:
        Enum.map(Announcement.Model.priorities(), &{&1, Announcement.Private.priority_label(&1)}),
      audiences: Enum.map(Announcement.Model.audiences(), &{&1, audience_label(&1)}),
      audience: dgettext("eyra-announcement", "form.audience.label"),
      publish_button: dgettext("eyra-announcement", "form.publish.button")
    }
  end

  defp audience_label(:group), do: dgettext("eyra-announcement", "form.audience.group")
  defp audience_label(:people), do: dgettext("eyra-announcement", "form.audience.people")

  defp published(false, _announcement, _assigns), do: nil

  defp published(true, %Announcement.Model{} = announcement, assigns) do
    %{
      text: dgettext("eyra-announcement", "form.published.notice"),
      notice: notice(Map.get(assigns, :compose_notice)),
      email_button: %{
        action: %{type: :send, event: "send_email", target: nil},
        face: %{type: :secondary, label: dgettext("eyra-announcement", "form.email.button")}
      },
      last_emailed: last_emailed(announcement, Map.get(assigns, :timezone) || @default_timezone)
    }
  end

  defp last_emailed(%Announcement.Model{last_emailed_at: nil}, _timezone),
    do: dgettext("eyra-announcement", "form.email.never")

  defp last_emailed(%Announcement.Model{last_emailed_at: at, last_emailed_count: count}, timezone) do
    dngettext(
      "eyra-announcement",
      "form.email.last.one",
      "form.email.last.other",
      count,
      count: count,
      date: Announcement.Private.short_datetime(at, timezone)
    )
  end

  defp audience(false, _announcement, _assigns), do: nil

  defp audience(true, announcement, assigns) do
    audience = %{
      announcement
      | audience: Map.get(assigns, :audience, announcement.audience),
        audience_filters: Map.get(assigns, :audience_filters, announcement.audience_filters),
        audience_user_ids: Map.get(assigns, :audience_user_ids, announcement.audience_user_ids)
    }

    recipient_count = length(Announcement.Public.list_audience_ids(audience))

    %{
      choice: audience.audience,
      group: group(audience),
      people: people(audience),
      recipient_count: recipient_count,
      summary: recipient_text(audience.audience, recipient_count),
      error: Map.get(assigns, :audience_error),
      notice: notice(Map.get(assigns, :compose_notice))
    }
  end

  defp group(%Announcement.Model{audience: :group, audience_filters: filters}) do
    %{
      creators_label: dgettext("eyra-announcement", "form.audience.creators"),
      filter_labels:
        Enum.map(Announcement.Public.audience_filters(), fn filter ->
          %{id: filter, value: filter_label(filter), active: filter in filters}
        end)
    }
  end

  defp group(_audience), do: nil

  defp filter_label(:publish), do: dgettext("eyra-announcement", "form.audience.filter.publish")
  defp filter_label(:pay_in), do: dgettext("eyra-announcement", "form.audience.filter.pay_in")

  defp people(%Announcement.Model{audience: :people, audience_user_ids: user_ids}) do
    people = Announcement.Public.list_audience_people(user_ids)

    %{
      people: people,
      users: Announcement.Public.list_audience_candidates(Enum.map(people, & &1.id))
    }
  end

  defp people(_audience), do: nil

  defp notice(nil), do: nil

  defp notice(:already_published),
    do: dgettext("eyra-announcement", "form.notice.already_published")

  defp notice(:changed_since_loaded),
    do: dgettext("eyra-announcement", "form.notice.changed_since_loaded")

  defp recipient_text(:group, 0), do: dgettext("eyra-announcement", "form.audience.none")

  defp recipient_text(:group, count) do
    dngettext(
      "eyra-announcement",
      "form.audience.count.one",
      "form.audience.count.other",
      count,
      count: count
    )
  end

  defp recipient_text(:people, 0), do: dgettext("eyra-announcement", "form.audience.people.none")

  defp recipient_text(:people, count) do
    dngettext(
      "eyra-announcement",
      "form.audience.people.count.one",
      "form.audience.people.count.other",
      count,
      count: count
    )
  end
end
