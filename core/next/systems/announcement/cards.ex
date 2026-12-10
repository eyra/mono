defmodule Next.Systems.Announcement.Cards do
  @moduledoc "Announcement cards shared by the Desktop preview and the full list."
  use NextWeb, :html

  alias Frameworks.Pixel.Grid
  alias Frameworks.Pixel.Tag
  alias Frameworks.Pixel.Text
  alias Next.Systems.Announcement

  def items(recipients, assigns), do: Enum.map(recipients, &item(&1, assigns))

  defp item(
         %Announcement.RecipientModel{
           read_at: read_at,
           announcement: %Announcement.Model{
             id: id,
             title: title,
             summary: summary,
             published_at: published_at
           }
         },
         assigns
       ) do
    %{
      id: id,
      title: title,
      summary: summary,
      published: Announcement.Private.published_date(published_at, timezone(assigns)),
      unread?: read_at == nil,
      path: Announcement.Private.page_path(id)
    }
  end

  defp timezone(assigns), do: Map.get(assigns, :timezone, "Etc/UTC")

  # A read card's label holds a non-breaking space: it keeps the label's height
  # without the word "Unread".
  defp unread_label(true), do: dgettext("eyra-announcement", "desktop.unread")
  defp unread_label(false), do: <<0xA0::utf8>>

  attr(:items, :list, required: true)

  def list(assigns) do
    ~H"""
    <Grid.dynamic>
      <%= for item <- @items do %>
        <.link
          navigate={item.path}
          id={"announcement_item_#{item.id}"}
          class="block h-full"
          data-testid="announcement-item"
          data-unread={to_string(item.unread?)}
        >
          <%!-- The cards in a row are as tall as the tallest one. The body (label, summary, date) has a fixed height and sits at the bottom, so it lines up across the row whatever the number of title lines. --%>
          <div
            data-testid="announcement-card"
            class="flex flex-col h-full rounded-lg bg-grey5 p-6 lg:pl-8 lg:pr-8 lg:pt-10 lg:pb-10"
          >
            <div class="text-title5 font-title5 lg:text-title3 lg:font-title3 text-grey1 break-words">
              <%= item.title %>
            </div>
            <div data-testid="announcement-body" class="flex flex-col gap-4 mt-auto pt-4">
              <%!-- A read card keeps the label's room, so its summary and date sit on the same lines as an unread card's. --%>
              <div
                data-testid="announcement-unread"
                class={unless item.unread?, do: "invisible"}
                aria-hidden={unless item.unread?, do: "true"}
              >
                <Tag.tag text={unread_label(item.unread?)} />
              </div>
              <%!-- Room for three lines, cut off beyond them, so the date doesn't move with the summary's length. --%>
              <Text.body_medium color="text-grey1">
                <div data-testid="announcement-summary" class="line-clamp-3 min-h-[3lh] break-words">
                  <%= item.summary %>
                </div>
              </Text.body_medium>
              <Text.sub_head color="text-grey2"><%= item.published %></Text.sub_head>
            </div>
          </div>
        </.link>
      <% end %>
    </Grid.dynamic>
    """
  end
end
