defmodule Next.Systems.Announcement.ComposePage do
  @moduledoc """
  The page of an announcement for admins, `/admin/announcement/:id`, opened
  from the list on the Admin page, where New announcement and Copy create the
  draft it opens (`Next.Systems.Announcement.AdminView`).

  Every change is saved at once, as elsewhere in Next: the fields, the
  audience (a group of creators, optionally only those with a license, or
  specific people added by email) and, once published, the kind, priority and
  text, which then show to the recipients right away
  (`Next.Systems.Announcement.Public.update_announcement/2`).

  A draft has one button, Publish: it publishes to the audience as saved, or
  shows below each field what Publish still needs
  (`Next.Systems.Announcement.Public.publish_announcement/1`). A published
  announcement has Send email instead, which emails its recipients the
  current text and can be used again
  (`Next.Systems.Announcement.Public.send_email/1`).

  Only system admins open it, and only while the `announcements` flag is on;
  every event checks both again.
  """
  use Systems.Content.Composer, {:live_workspace, :live_nest}
  use NextWeb, :verified_routes

  import Frameworks.Pixel.Form

  alias Frameworks.GreenLight.AccessDeniedError
  alias Frameworks.Pixel.Button
  alias Frameworks.Pixel.Selector
  alias Frameworks.Pixel.Text
  alias Next.Systems.Announcement
  alias Systems.Account
  alias Systems.Admin

  on_mount({MicaWeb.Live.Hook.Timezone, __MODULE__})

  @text_params ~w(kind title summary priority)

  # Org admins have the `:admin` role too, so the page checks for a system
  # admin itself.
  @impl true
  def get_model(params, _session, %{assigns: %{current_user: user}}) do
    cond do
      not feature_enabled?(:announcements) ->
        raise Ecto.NoResultsError, queryable: Announcement.Model

      not Admin.Public.admin?(user) ->
        raise AccessDeniedError, "Only system admins compose"

      true ->
        get!(Map.get(params, "id"))
    end
  end

  # Ids are bigints: anything else, such as 0 or a number too big for the
  # column, is an unknown announcement rather than a database error.
  @max_id 9_223_372_036_854_775_807

  defp get!(id) do
    with true <- is_binary(id),
         {id, ""} when id in 1..@max_id <- Integer.parse(id),
         %Announcement.Model{} = announcement <- Announcement.Public.get_announcement(id) do
      announcement
    else
      _ -> raise Ecto.NoResultsError, queryable: Announcement.Model
    end
  end

  @impl true
  def mount(_params, _session, %{assigns: %{model: announcement}} = socket) do
    {:ok, socket |> open(announcement) |> update_view_model()}
  end

  @impl true
  def handle_event(event, params, socket) do
    if allowed?(socket) do
      handle_allowed_event(event, params, socket)
    else
      {:noreply, socket}
    end
  end

  # The people editor (`Systems.Account.PeopleEditorComponent`) adds and
  # removes the people the announcement goes to. It only offers confirmed
  # creators, and only those are kept.
  @impl true
  def handle_info({:add_user, %{user: %{id: user_id}}}, socket) do
    if allowed?(socket) do
      {:noreply, change_people(socket, &Enum.uniq(&1 ++ [user_id]))}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def handle_info({:remove_user, %{user: %{id: user_id}}}, socket) do
    if allowed?(socket) do
      {:noreply, change_people(socket, &List.delete(&1, user_id))}
    else
      {:noreply, socket}
    end
  end

  defp change_people(%{assigns: %{audience_user_ids: user_ids}} = socket, change) do
    user_ids =
      user_ids
      |> change.()
      |> Announcement.Public.list_audience_people()
      |> Enum.map(& &1.id)

    socket
    |> assign(audience_user_ids: user_ids, audience_error: nil)
    |> save(%{})
  end

  defp allowed?(%{assigns: %{current_user: user}}),
    do: feature_enabled?(:announcements) and Admin.Public.admin?(user)

  # Every change of the form is saved. The radio for the audience is part of
  # the form; the filter chips and people are not.
  defp handle_allowed_event("change_announcement", params, socket) do
    socket = change_audience(socket, get_in(params, ["announcement", "audience"]))
    {:noreply, save(socket, form_attrs(params))}
  end

  # The filter chips are rendered here rather than with `Frameworks.Pixel.Selector`:
  # its client-side toggle targets every chip with the same id on the page.
  defp handle_allowed_event(
         "toggle_audience_filter",
         %{"filter" => filter},
         %{assigns: %{audience_filters: filters}} = socket
       ) do
    case Enum.find(Announcement.Public.audience_filters(), &(to_string(&1) == filter)) do
      nil ->
        {:noreply, socket}

      filter ->
        filters = if filter in filters, do: List.delete(filters, filter), else: [filter | filters]

        {
          :noreply,
          socket |> assign(audience_filters: filters, audience_error: nil) |> save(%{})
        }
    end
  end

  # Publish submits the form, so the latest text is saved before publishing.
  # Enter in a field submits it with the hidden first button, which only saves.
  defp handle_allowed_event("submit_announcement", %{"publish" => _} = params, socket) do
    case store(socket, form_attrs(params)) do
      {:ok, socket} -> {:noreply, publish(socket)}
      {:error, socket} -> {:noreply, socket}
    end
  end

  defp handle_allowed_event("submit_announcement", params, socket) do
    {:noreply, save(socket, form_attrs(params))}
  end

  defp handle_allowed_event(
         "send_email",
         _params,
         %{assigns: %{announcement: announcement}} = socket
       ) do
    case Announcement.Public.send_email(announcement) do
      {:ok, emailed} ->
        {:noreply, socket |> assign(announcement: emailed) |> update_view_model()}

      {:error, _reason} ->
        {:noreply, socket}
    end
  end

  defp handle_allowed_event(_event, _params, socket), do: {:noreply, socket}

  defp change_audience(socket, audience) when is_binary(audience) do
    case Enum.find(Announcement.Model.audiences(), &(to_string(&1) == audience)) do
      nil -> socket
      audience -> assign(socket, audience: audience, audience_error: nil)
    end
  end

  defp change_audience(socket, _audience), do: socket

  # Only the fields the browser sent: a field it left out keeps its value. The
  # editor's field is named after the body field with an `_input` suffix
  # (`Frameworks.Pixel.Form.wysiwyg_area/1`). The audience is never taken
  # from the browser.
  defp form_attrs(params) do
    attrs =
      params
      |> Map.get("announcement", %{})
      |> Map.take(@text_params)

    case Map.fetch(params, "announcement[body]_input") do
      {:ok, body} -> Map.put(attrs, "body", body)
      :error -> attrs
    end
  end

  defp save(socket, attrs) do
    {_result, socket} = store(socket, attrs)
    socket
  end

  # Saves the changes; `:error` when the save was refused, which leaves
  # nothing to publish.
  defp store(%{assigns: %{announcement: announcement}} = socket, attrs) do
    attrs = put_audience(attrs, socket)

    case Announcement.Public.update_announcement(announcement, attrs) do
      {:ok, saved} ->
        {:ok,
         socket
         |> assign(announcement: saved, form: announcement_form(saved), compose_notice: nil)
         |> update_view_model()}

      {:error, reason} when reason in [:already_published, :changed_since_loaded] ->
        {:error, socket |> assign(compose_notice: reason) |> update_view_model()}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:error,
         socket
         |> assign(form: to_form(%{changeset | action: :validate}, as: :announcement))
         |> update_view_model()}
    end
  end

  defp put_audience(attrs, %{assigns: %{announcement: %{published_at: %DateTime{}}}}), do: attrs

  defp put_audience(attrs, %{assigns: assigns}) do
    Map.merge(attrs, %{
      "audience" => assigns.audience,
      "audience_filters" => assigns.audience_filters,
      "audience_user_ids" => assigns.audience_user_ids
    })
  end

  # Publishes the announcement as just saved.
  defp publish(%{assigns: %{announcement: announcement}} = socket) do
    case Announcement.Public.publish_announcement(announcement) do
      {:ok, %{id: id}} ->
        socket |> open(Announcement.Public.get_announcement!(id)) |> update_view_model()

      {:error, %Ecto.Changeset{errors: errors} = changeset} ->
        socket
        |> assign(
          form: to_form(changeset, as: :announcement),
          audience_error: audience_error(errors)
        )
        |> update_view_model()

      {:error, reason} when reason in [:already_published, :changed_since_loaded] ->
        socket |> assign(compose_notice: reason) |> update_view_model()
    end
  end

  defp audience_error(errors) do
    Enum.find_value(errors, fn
      {field, {message, _}} when field in [:audience, :audience_user_ids] -> message
      _ -> nil
    end)
  end

  defp open(socket, %Announcement.Model{} = announcement) do
    assign(socket,
      announcement: announcement,
      form: announcement_form(announcement),
      audience: announcement.audience,
      audience_filters: announcement.audience_filters,
      audience_user_ids: announcement.audience_user_ids,
      audience_error: nil,
      compose_notice: nil
    )
  end

  defp announcement_form(announcement) do
    announcement |> Ecto.Changeset.change() |> to_form(as: :announcement)
  end

  defp radio_items(options, value) do
    value = to_string(value)

    Enum.map(options, fn {id, label} ->
      %{id: id, value: label, active: to_string(id) == value}
    end)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <.live_workspace title={@vm.title} menus={@menus} modal={@modal} socket={@socket}>
      <Area.page>
        <Margin.y id={:page_top} />
        <div data-testid="announcement-compose-page">
          <Text.title2><%= @vm.heading %></Text.title2>
          <.spacing value="M" />

          <%= if @vm.published do %>
            <.compose form={@form} labels={@vm.form} audience={nil} />
            <.spacing value="M" />
            <Text.body_medium testid="announcement-published-notice"><%= @vm.published.text %></Text.body_medium>
            <.notice text={@vm.published.notice} />
            <.spacing value="M" />
            <div class="flex flex-row flex-wrap items-center gap-6">
              <button
                type="button"
                phx-click="send_email"
                phx-disable-with={@vm.published.email_label}
                class="cursor-pointer"
                data-testid="send-email-button"
              >
                <Button.Face.secondary label={@vm.published.email_label} />
              </button>
              <Text.body_medium testid="announcement-last-emailed"><%= @vm.published.last_emailed %></Text.body_medium>
            </div>
          <% end %>

          <%= if @vm.audience do %>
            <.compose form={@form} labels={@vm.form} audience={@vm.audience.choice} />
            <.spacing value="S" />
            <.audience audience={@vm.audience} current_user={@current_user} />
            <.notice text={@vm.audience.notice} />
            <.spacing value="M" />
            <button
              type="submit"
              form="announcement_form"
              name="publish"
              value="true"
              class="cursor-pointer"
              data-testid="publish-announcement-button"
            >
              <Button.Face.primary label={@vm.form.publish_button} />
            </button>
          <% end %>
          <.spacing value="L" />
        </div>
      </Area.page>
    </.live_workspace>
    """
  end

  attr(:text, :string, default: nil)

  defp notice(assigns) do
    ~H"""
    <%= if @text do %>
      <.spacing value="S" />
      <Text.body_medium testid="announcement-compose-notice" color="text-warning">
        <%= @text %>
      </Text.body_medium>
    <% end %>
    """
  end

  attr(:form, :any, required: true)
  attr(:labels, :map, required: true)
  attr(:audience, :atom, default: nil)

  # The audience can't change once it is published, so it is left out then.
  # Enter in a field submits the form with its first submit button: the
  # hidden one, which only saves.
  defp compose(assigns) do
    ~H"""
    <.form
      id="announcement_form"
      for={@form}
      phx-change="change_announcement"
      phx-submit="submit_announcement"
      data-testid="announcement-form"
    >
      <button type="submit" class="hidden" tabindex="-1" aria-hidden="true" />
      <.radio_group
        form={@form}
        field={:kind}
        label_text={@labels.kind}
        items={radio_items(@labels.kinds, @form[:kind].value)}
      />
      <.spacing value="S" />
      <.text_input form={@form} field={:title} label_text={@labels.title} maxlength="255" />
      <.text_input form={@form} field={:summary} label_text={@labels.summary} />
      <.wysiwyg_area form={@form} field={:body} label_text={@labels.body} attachments={false} />
      <.radio_group
        form={@form}
        field={:priority}
        label_text={@labels.priority}
        label_subtitle={@labels.priority_hint}
        items={radio_items(@labels.priorities, @form[:priority].value)}
      />
      <%= if @audience do %>
        <.radio_group
          form={@form}
          field={:audience}
          label_text={@labels.audience}
          items={radio_items(@labels.audiences, @audience)}
        />
      <% end %>
    </.form>
    """
  end

  # Outside the form: the filter chips and the people editor's search bar
  # are forms of their own.
  attr(:audience, :map, required: true)
  attr(:current_user, :map, required: true)

  defp audience(assigns) do
    ~H"""
    <div data-testid="announcement-audience">
      <%= if @audience.group do %>
        <div class="flex flex-row flex-wrap gap-3 items-center">
          <Selector.Item.label item={%{value: @audience.group.creators_label, active: true}} />
          <%= for item <- @audience.group.filter_labels do %>
            <div
              class="cursor-pointer select-none"
              phx-click="toggle_audience_filter"
              phx-value-filter={item.id}
              data-testid={"audience-filter-#{item.id}"}
            >
              <Selector.Item.label item={item} />
            </div>
          <% end %>
        </div>
      <% end %>
      <%= if @audience.people do %>
        <div data-testid="announcement-people">
          <.live_component
            module={Account.PeopleEditorComponent}
            id="announcement_people"
            people={@audience.people.people}
            find_user={&Announcement.Public.get_audience_person_by_email/1}
            current_user={@current_user}
            keep_last={false}
            confirm_self_removal={false}
          />
        </div>
      <% end %>
      <.spacing value="S" />
      <Text.body_medium testid="announcement-summary"><%= @audience.summary %></Text.body_medium>
      <%= if @audience.error do %>
        <div class="text-caption font-caption text-warning mt-2" data-testid="announcement-audience-error">
          <%= @audience.error %>
        </div>
      <% end %>
    </div>
    """
  end
end
