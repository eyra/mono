defmodule Systems.Fund.FundingPageBuilder do
  use Gettext, backend: MicaWeb.Gettext

  alias Systems.Admin

  def view_model(user, _assigns) do
    create_fund = %{
      state: :transparent,
      title: dgettext("eyra-fund", "funding.funds.new.title"),
      icon: {:static, "add_tertiary"},
      action: %{type: :send, event: "create_fund", item: "first", target: false}
    }

    edit_button = %{
      action: %{type: :send, event: "edit_fund", target: false},
      face: %{type: :label, label: dgettext("eyra-fund", "edit.button.label"), icon: :edit}
    }

    %{
      create_fund: create_fund,
      edit_button: edit_button,
      deposit_button: deposit_button(Admin.Public.admin?(user)),
      user: user,
      active_menu_item: :projects
    }
  end

  defp deposit_button(false), do: nil

  defp deposit_button(true) do
    %{
      action: %{type: :send, event: "deposit_money", target: false},
      face: %{
        type: :label,
        label: dgettext("eyra-fund", "deposit.button.label"),
        icon: :deposit
      }
    }
  end
end
