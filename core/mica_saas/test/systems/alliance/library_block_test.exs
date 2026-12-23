defmodule MicaSaas.Systems.Alliance.LibraryBlockTest do
  @moduledoc """
  A panel operator adds their Alliance's questionnaire block from the workflow library and
  fills in its questionnaire ID (UC-SENSE-11).
  """
  use MicaSaasWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  alias Mica.Repo
  alias Systems.Alliance
  alias Systems.Assignment
  alias Systems.Org
  alias Systems.Workflow

  defmodule HostView do
    use MicaSaasWeb, :live_view_fabric

    @impl true
    def mount(_params, %{"child" => child, "params" => params}, socket) do
      fabric = %Fabric.Model{parent: nil, self: %Fabric.LiveView.RefModel{pid: self()}}

      {
        :ok,
        socket
        |> assign(fabric: fabric, child_module: child, child_params: params)
        |> compose_child(:child)
      }
    end

    @impl true
    def compose(:child, %{child_module: module, child_params: params}) do
      %{module: module, params: params}
    end

    @impl true
    def render(assigns) do
      ~H"""
      <.child name={:child} fabric={@fabric} />
      """
    end

    @impl true
    def handle_info(_message, socket), do: {:noreply, socket}
  end

  setup %{conn: conn} do
    user = Factories.insert!(:creator)
    org = Factories.insert!(:org_node, %{identifier: ["panel", "#{System.unique_integer()}"]})
    :ok = Org.Public.add_member(org, user)

    liss =
      Repo.insert!(%Alliance.Model{
        org: org,
        name: "LISS",
        key: "liss",
        identity_provider: "centerdata",
        launch_url: "https://quest.example.org/launch",
        audience: "https://quest.example.org",
        issuer: "https://quest.example.org",
        result_jwks_url: "https://quest.example.org/jwks.json"
      })

    {:ok, conn: Map.put(conn, :request_path, "/assignment/content"), user: user, liss: liss}
  end

  defp open(conn, module, params) do
    {:ok, view, _html} =
      live_isolated(conn, HostView, session: %{"child" => module, "params" => params})

    view
  end

  test "the library shows the Alliance's block, and adding it stores the Alliance", %{
    conn: conn,
    user: user,
    liss: liss
  } do
    workflow =
      Factories.insert!(:workflow, %{auth_node: Factories.build(:auth_node)})
      |> Repo.preload(:items)

    # Built by hand to exercise the builder's add path: in the CMS a template declares the
    # block (`Next.Systems.Study.Template`) and `Assignment.Private.workflow_config/2`
    # resolves it
    workflow_config =
      :questionnaire
      |> Assignment.Private.get_template()
      |> Assignment.Template.workflow_config()
      |> then(fn %{library: library} = config ->
        block = Alliance.Public.library_item("liss", "Panel questionnaire", "Its text.")
        %{config | library: %{library | items: library.items ++ [block]}}
      end)
      |> Alliance.Public.resolve_library_items(user)

    view =
      open(conn, Workflow.BuilderView, %{
        id: :builder,
        title: "Workflow",
        description: "",
        workflow: workflow,
        workflow_config: workflow_config,
        user: user,
        timezone: "Europe/Amsterdam",
        uri_origin: "",
        director: :assignment,
        content_flags: %{}
      })

    item_id = "alliance_questionnaire_#{liss.id}"

    assert has_element?(
             view,
             "[data-testid='library-item-#{item_id}']",
             "Panel questionnaire"
           )

    refute has_element?(view, "[data-testid='library-item-#{item_id}']", "LISS")

    # The library's add button has an empty phx-target, the closest component in a browser,
    # which LiveViewTest can't click: send its event to the builder
    view
    |> with_target("[data-phx-component]:has(#item_builder)")
    |> render_click("add", %{"item" => item_id})

    assert [%{tool_ref: %{special: :questionnaire, alliance_tool: tool}}] =
             Workflow.Public.list_items(workflow.id, tool_ref: :alliance_tool)

    assert tool.alliance_id == liss.id
  end

  @field_error "[id$='questionnaire_id_error_message']"

  test "the form asks for the questionnaire ID, shows no error without one, and saves it", %{
    conn: conn,
    user: user,
    liss: liss
  } do
    tool = Factories.insert!(:alliance_tool, %{alliance: liss})

    view =
      open(conn, Alliance.ToolForm, %{
        id: :tool_form,
        entity: tool,
        callback_url: "https://next.example.org/alliance/callback",
        user: user
      })

    html = render(view)
    # Only the questionnaire ID: no explanation panel, and nowhere the survey host's name
    refute html =~ "LISS"
    refute has_element?(view, "#tool_form_alliance_tool_form .bg-grey1")
    assert has_element?(view, "[data-testid='alliance-questionnaire-id']")

    assert [_id_field] =
             view
             |> element("#tool_form_alliance_tool_form")
             |> render()
             |> Floki.parse_fragment!()
             |> Floki.find("input:not([type='hidden'])")

    refute has_element?(view, @field_error)
    refute html =~ "disabled"
    refute html =~ "Qualtrics"

    view
    |> form("#tool_form_alliance_tool_form", %{tool_model: %{questionnaire_id: "sel1"}})
    |> render_change()

    refute has_element?(view, @field_error)
    assert %Alliance.ToolModel{questionnaire_id: "sel1"} = Repo.get!(Alliance.ToolModel, tool.id)
  end
end
