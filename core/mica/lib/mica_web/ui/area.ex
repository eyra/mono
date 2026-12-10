defmodule MicaWeb.UI.Area do
  use Phoenix.Component

  import Phoenix.Component, except: [form: 1]

  @doc """
  Renders `page/1`, `form/1`, `sheet/1` or `full_page/1` for `type` `:page`,
  `:form`, `:sheet` or `:fullpage`. The compiler warns about a literal `type`
  outside these values; a runtime value outside them renders nothing.
  """
  attr(:type, :atom, required: true, values: [:page, :form, :sheet, :fullpage])
  slot(:inner_block, required: true)

  def dynamic(assigns) do
    ~H"""
    <%= if @type === :page do %>
      <.page>
        <%= render_slot(@inner_block) %>
      </.page>
    <% end %>
    <%= if @type === :form do %>
      <.form>
        <%= render_slot(@inner_block) %>
      </.form>
    <% end %>
    <%= if @type === :sheet do %>
      <.sheet>
        <%= render_slot(@inner_block) %>
      </.sheet>
    <% end %>
    <%= if @type === :fullpage do %>
      <.full_page>
        <%= render_slot(@inner_block) %>
      </.full_page>
    <% end %>
    """
  end

  @doc """
  The page's outer chrome: owns the horizontal page margins (`mx-6 lg:mx-14`)
  and wraps everything on the page that is not full-bleed.
  """
  attr(:class, :string, default: "")
  slot(:inner_block, required: true)

  def page(assigns) do
    ~H"""
    <div class={"flex w-full #{@class}"}>
      <div class="flex-grow min-w-0 mx-6 lg:mx-14">
        <div class="w-full">
          <%= render_slot(@inner_block) %>
        </div>
      </div>
    </div>
    """
  end

  attr(:class, :string, default: "")
  slot(:inner_block, required: true)

  def form(assigns) do
    ~H"""
    <div class={"flex justify-center items-start #{@class}"}>
      <div class="flex-grow sm:max-w-form">
        <%= render_slot(@inner_block) %>
      </div>
    </div>
    """
  end

  attr(:class, :string, default: "")
  slot(:inner_block, required: true)

  def sheet(assigns) do
    ~H"""
    <div class={"flex justify-center items-start #{@class}"}>
      <div class="flex-grow mx-6 sm:mx-0 sm:max-w-sheet">
        <%= render_slot(@inner_block) %>
      </div>
    </div>
    """
  end

  attr(:class, :string, default: "")
  slot(:inner_block, required: true)

  def full_page(assigns) do
    ~H"""
    <div class={@class}>
      <div>
        <%= render_slot(@inner_block) %>
      </div>
    </div>
    """
  end

  @doc """
  Cancels the horizontal margin of a parent `Area.page`. Use inside
  `Area.page` for elements that should span edge-to-edge — e.g. a
  full-bleed `<.line>` below a tabbar, or a banner.
  """
  attr(:class, :string, default: "")
  slot(:inner_block, required: true)

  def full_bleed(assigns) do
    ~H"""
    <div class={"-mx-6 lg:-mx-14 #{@class}"}>
      <%= render_slot(@inner_block) %>
    </div>
    """
  end
end
