defmodule Systems.NextAction.View do
  use MicaWeb, :html

  alias Systems.NextAction

  attr(:title, :string, required: true)
  attr(:description, :string, required: true)
  attr(:cta_label, :string, required: true)
  attr(:cta_action, :map, required: true)
  attr(:action_type, :atom, default: nil)
  attr(:key, :string, default: nil)

  attr(:title_css, :string,
    default: "font-title6 text-title6 md:font-title5 md:text-title5 text-grey1"
  )

  attr(:subtitle_css, :string, default: "text-bodysmall md:text-bodymedium font-body text-grey1")

  def highlight(assigns) do
    ~H"""
    <div data-testid="next-action-highlight">
      <.normal {assign(assigns, :style, :tertiary)} />
    </div>
    """
  end

  attr(:title, :string, required: true)
  attr(:description, :string, required: true)
  attr(:cta_label, :string, required: true)
  attr(:cta_action, :map, required: true)
  attr(:action_type, :atom, default: nil)
  attr(:key, :string, default: nil)
  attr(:style, :string, default: nil)

  attr(:title_css, :string,
    default: "font-title6 text-title6 md:font-title5 md:text-title5 text-grey1"
  )

  attr(:subtitle_css, :string, default: "text-bodysmall md:text-bodymedium font-body text-grey1")

  def normal(assigns) do
    assigns =
      assign(assigns, %{
        colors: colors(assigns),
        action: NextAction.Public.open_action(assigns)
      })

    ~H"""
    <Button.action {@action}>
      <div class={"p-4 md:p-6 flex flex-wrap items-center gap-4 rounded-md #{@colors.bg}"}>
        <div class="flex-1 min-w-[16rem]">
          <div class={"#{@title_css} mb-2 break-words"}>
            <%= @title %>
          </div>
          <div class={"#{@subtitle_css} break-words"}>
            <%= @description %>
          </div>
        </div>
        <div class={"font-button text-button text-center p-3 rounded-md whitespace-nowrap #{@colors.button}"}>
          <%= @cta_label %>
        </div>
      </div>
    </Button.action>
    """
  end

  defp colors(%{style: :tertiary}) do
    %{
      bg: "bg-tertiary",
      text: "text-grey1",
      button: "bg-grey1 text-white",
      icon: "text-grey1"
    }
  end

  defp colors(%{style: :warning}) do
    %{
      bg: "bg-warning",
      text: "text-grey1",
      button: "bg-grey1 text-white",
      icon: "text-grey1"
    }
  end

  defp colors(_) do
    %{
      bg: "bg-grey5",
      text: "text-grey1",
      button: "bg-primary text-white",
      icon: "text-primary"
    }
  end
end
