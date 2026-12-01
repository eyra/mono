defmodule Next.Systems.Liss.HelpdeskBFFPage do
  @moduledoc """
  The `helpdesk` page for `panel=liss`: how to reach the LISS helpdesk, by email or
  phone, and when. The app shows it in a sheet. Empty for another panel.
  """
  @behaviour Systems.BFF.Page

  use Gettext, backend: MicaWeb.Gettext

  alias Systems.BFF.Blocks

  @email "info@lisspanel.nl"
  @phone "0800 – 023 14 15"
  @phone_uri "tel:08000231415"

  @impl true
  def view_model(_user, %{panel: "liss"}) do
    {[
       %Blocks.Section{
         id: "contact",
         title: dgettext("eyra-liss", "helpdesk.title"),
         body: dgettext("eyra-liss", "helpdesk.body")
       },
       %Blocks.Section{
         id: "email",
         title: @email,
         to: "mailto:#{@email}",
         image_url: "/images/liss/mail.png"
       },
       %Blocks.Section{
         id: "phone",
         title: "#{@phone} #{dgettext("eyra-liss", "helpdesk.phone.free")}",
         to: @phone_uri,
         image_url: "/images/liss/phone.png"
       },
       %Blocks.Section{
         id: "hours",
         title: dgettext("eyra-liss", "helpdesk.hours.title"),
         body: dgettext("eyra-liss", "helpdesk.hours.body")
       }
     ], []}
  end

  def view_model(_user, _params), do: {[], []}
end
