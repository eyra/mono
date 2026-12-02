defmodule Next.Systems.Liss.HelpdeskBFFPage do
  @moduledoc """
  The `helpdesk` page for `panel=liss`: how to reach the LISS helpdesk, by email or
  phone, and when. The app shows it in a sheet. Empty for another panel.
  """
  @behaviour Systems.BFF.Page

  use Gettext, backend: MicaWeb.Gettext

  alias Systems.BFF.Blocks

  # LISS's own contact details, so in Next's LISS system rather than in config: a
  # bundle's config may only set the SaaS, its account methods and its pool assets
  # (Next.Config.BundleConfigTest).
  @helpdesk %{email: "info@lisspanel.nl", phone: "0800 – 023 14 15", phone_uri: "tel:08000231415"}

  @impl true
  def view_model(_user, %{panel: "liss"}), do: {blocks(@helpdesk), []}

  def view_model(_user, _params), do: {[], []}

  defp blocks(%{email: email, phone: phone, phone_uri: phone_uri}) do
    [
      %Blocks.Section{
        id: "contact",
        title: dgettext("eyra-liss", "helpdesk.title"),
        body: dgettext("eyra-liss", "helpdesk.body")
      },
      %Blocks.Section{
        id: "email",
        title: email,
        to: "mailto:#{email}",
        image_url: "/images/liss/mail.png"
      },
      %Blocks.Section{
        id: "phone",
        title: "#{phone} #{dgettext("eyra-liss", "helpdesk.phone.free")}",
        to: phone_uri,
        image_url: "/images/liss/phone.png"
      },
      %Blocks.Section{
        id: "hours",
        title: dgettext("eyra-liss", "helpdesk.hours.title"),
        body: dgettext("eyra-liss", "helpdesk.hours.body")
      }
    ]
  end
end
