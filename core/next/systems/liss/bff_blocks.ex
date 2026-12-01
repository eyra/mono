defmodule Next.Systems.Liss.BFFBlocks do
  @moduledoc """
  The blocks the LISS Home and panel page share.

  The hero and the empty-state illustration are the Figma exports (@2x); the logo and
  icons are placeholders cropped from the designs until their exports exist.
  """
  use Gettext, backend: MicaWeb.Gettext

  alias Systems.Assignment
  alias Systems.BFF.Blocks

  @logo "/images/liss/logo.png"

  def logo, do: @logo

  def panel_path, do: "/bff/page/panel?panel=liss"

  @doc "A questionnaire to start, which opens its assignment; with the LISS logo on Home."
  def available(%Assignment.Model{id: id} = assignment, opts \\ []) do
    %Blocks.Section{
      id: "available/assignment/#{id}",
      title: title(assignment),
      to: "/assignment/#{id}",
      image_url: if(opts[:logo], do: @logo),
      style: :tinted
    }
  end

  @doc "A finished questionnaire, which opens nothing."
  def finished(%Assignment.Model{id: id} = assignment),
    do: %Blocks.Section{id: "finished/assignment/#{id}", title: title(assignment), style: :muted}

  def empty_image(id),
    do: %Blocks.Image{id: id, image_url: "/images/liss/no_studies.png"}

  defp title(%Assignment.Model{info: %{title: "" <> title}}), do: title
  defp title(_assignment), do: dgettext("eyra-liss", "questionnaire.untitled")
end
