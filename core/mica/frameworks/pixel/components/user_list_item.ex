defmodule Frameworks.Pixel.UserListItem do
  @moduledoc """
  A person's row in a `<table>`: photo, name, email, an optional `info` text,
  action buttons and an optional confirmation row.

  A function component, not a LiveComponent: a new LiveComponent row can take
  its template from a row that is being removed at that moment (the search
  result after Add), and LiveView 1.1's client then renders the new row empty
  on its next update.
  """
  use MicaWeb, :html

  alias Frameworks.Pixel.Button
  alias Frameworks.Pixel.Text

  attr(:item, :map, required: true)

  def row(assigns) do
    ~H"""
    <tbody>
      <tr class="h-12">
        <td class="w-[44px]">
          <img
            src={@item.photo_url}
            class="rounded-full w-8 h-8 border-2 border-grey4"
            alt=""
          />
        </td>
        <td>
          <Text.label><%= @item.name %></Text.label>
        </td>
        <td>
          <Text.body_small><%= @item.email %></Text.body_small>
          <%= if @item[:info] do %>
            <div class="sm:hidden">
              <Text.body_small color="text-grey2"><%= @item[:info] %></Text.body_small>
            </div>
          <% end %>
        </td>
        <%= if @item[:info] do %>
          <td class="hidden sm:table-cell">
            <Text.body_small color="text-grey2"><%= @item[:info] %></Text.body_small>
          </td>
        <% end %>
        <%= if @item.action_buttons do %>
          <td>
            <div class="flex flex-row">
              <div class="flex-grow" />
              <Button.dynamic_bar buttons={@item.action_buttons} />
            </div>
          </td>
        <% end %>
      </tr>
      <%= if @item[:confirm_row_visible?] do %>
        <tr class="h-12 text-white bg-primary">
          <%= if @item[:confirm_row_text] do %>
            <td colspan="3" class="px-2">
              <Text.body_small color="text-white"><%= @item[:confirm_row_text] %></Text.body_small>
            </td>
          <% end %>
          <%= if @item[:confirm_row_action_buttons] do %>
            <td class="px-2">
              <div class="flex flex-grow justify-end">
                <div class="flex-grow" />
                <Button.dynamic_bar buttons={@item[:confirm_row_action_buttons]}/>
              </div>
            </td>
          <% end %>
        </tr>
      <% end %>
    </tbody>
    """
  end
end
