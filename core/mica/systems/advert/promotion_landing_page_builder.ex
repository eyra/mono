defmodule Systems.Advert.PromotionLandingPageBuilder do
  use MicaWeb, :verified_routes
  use Gettext, backend: MicaWeb.Gettext

  alias Phoenix.LiveView

  alias MicaWeb.ReturnTo
  alias Frameworks.Pixel.Logo
  alias Systems.Advert
  alias Systems.Pool
  alias Systems.Promotion
  alias Systems.Assignment

  def view_model(
        %Advert.Model{
          id: id,
          submission:
            %{
              pool: %{name: pool_name}
            } = submission,
          promotion: promotion,
          assignment:
            %{
              info: %{logo_url: logo_url} = info
            } = assignment
        } = advert,
        _assigns
      ) do
    assignment
    |> Assignment.Model.language()
    |> MicaWeb.Live.Hook.Locale.put_locale()

    extra = Map.take(promotion, [:image_id | Promotion.Model.plain_fields()])
    icon_url = Logo.path(pool_name, {:pool, {:wide, :dark}})

    %{
      id: id,
      icon_url: icon_url,
      logo_url: logo_url,
      themes: themes(promotion),
      highlights: highlights(assignment, submission),
      call_to_action: apply_call_to_action(advert),
      language: Assignment.Model.language(assignment),
      devices: Assignment.InfoModel.devices(info),
      active_menu_item: :projects
    }
    |> Map.merge(extra)
  end

  defp themes(%{themes: themes}, themes_module \\ Advert.Themes) do
    themes
    |> themes_module.labels()
    |> Enum.filter(& &1.active)
    |> Enum.map_join(", ", & &1.value)
  end

  defp highlights(assignment, submission) do
    [
      Advert.Builders.Highlight.view_model({submission, assignment}, :reward),
      Advert.Builders.Highlight.view_model(assignment, :duration),
      Advert.Builders.Highlight.view_model(assignment, :status)
    ]
  end

  defp apply_call_to_action(%Advert.Model{} = advert) do
    %{
      label: dgettext("eyra-advert", "promotion.apply.button"),
      target: %{type: :event, value: "apply"},
      advert: advert,
      handle: &handle_apply/1
    }
  end

  # Three cases:
  #   * anonymous visitor  → participant auth identify → pool join → assignment
  #     (a new account signs up as a participant, not as a creator)
  #     (nested return_to's carry the destination through the whole flow)
  #   * existing member    → straight to the assignment
  #   * signed-in non-member → pool join gate → assignment
  def handle_apply(
        %{
          assigns: %{
            current_user: current_user,
            vm: %{
              call_to_action: %{
                advert: %{assignment: %{id: id}, promotion: promotion, submission: %{pool: pool}}
              }
            }
          }
        } = socket
      ) do
    Promotion.Private.log_performance_event(promotion, :clicks)
    apply_path = ~m"/assignment/#{id}/apply"
    slug = Pool.Model.slug(pool)

    cond do
      is_nil(current_user) ->
        join_path = ReturnTo.append(~m"/pool/#{slug}/join", apply_path)

        LiveView.push_navigate(socket,
          to: ReturnTo.append(Mica.SaaS.module().identify_page(:participant), join_path)
        )

      Pool.Public.participant?(pool, current_user) ->
        LiveView.push_navigate(socket, to: apply_path)

      true ->
        LiveView.push_navigate(socket, to: ReturnTo.append(~m"/pool/#{slug}/join", apply_path))
    end
  end
end
