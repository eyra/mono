defmodule Next.Frameworks.E2E.Controller do
  @moduledoc """
  API endpoint for E2E test fixture setup.

  Creates test users and assignments needed for E2E tests.
  Only available when the :e2e feature is enabled via ENABLED_APP_FEATURES.

  POST /api/e2e/setup
  Requires authenticated service account session.

  Returns:
  {
    "researcher_email": "e2e-researcher@eyra.co",
    "researcher_password": "...",
    "participant_email": "e2e-participant@eyra.co",
    "participant_password": "...",
    "donate_assignment_path": "/a/xyz123",
    "pdf_assignment_path": "/a/pdf123",
    "admin_email": "e2e-admin@eyra.co",
    ...
  }

  The admin, license and institute keys come from
  `Next.Frameworks.E2E.AccessFixtures`; those accounts sign in with
  `researcher_password`.
  """
  use NextWeb, {:controller, [formats: [:json]]}
  use Mica.FeatureFlags

  require Logger

  alias Mica.Repo
  alias Systems.Account
  alias Systems.Advert
  alias Systems.Affiliate
  alias Systems.Assignment
  alias Systems.Content
  alias Systems.Feldspar
  alias Systems.License
  alias Systems.Org
  alias Systems.Pool
  alias Systems.Project

  @service_email "e2e@eyra.service"
  @service_password "E2EServicePassword123!"
  @researcher_email "e2e-researcher@eyra.co"
  @researcher_b_email "e2e-researcher-b@eyra.co"
  @participant_email "e2e-participant@eyra.co"
  @e2e_password "E2ETestPassword123!"

  # Feldspar app release for E2E testing
  @feldspar_release_url "https://github.com/eyra/feldspar/releases/download/2026-02-25_5_milestone-6/feldspar_milestone-6_2026-02-25_5.zip"
  @feldspar_filename "feldspar_e2e.zip"

  @doc """
  Bootstrap endpoint - creates the E2E service user.
  No authentication required, but only works when :e2e feature is enabled.
  Call this once before running E2E tests.
  """
  def bootstrap(conn, _params) do
    if feature_enabled?(:e2e) do
      service_user = get_or_create_service_user()

      json(conn, %{
        service_email: service_user.email,
        service_password: @service_password,
        message:
          "Service user ready. Use /api/service/login to authenticate, then call /api/e2e/setup"
      })
    else
      conn
      |> put_status(403)
      |> json(%{error: "E2E bootstrap not available (enable :e2e feature)"})
    end
  end

  @doc """
  Directly activates a user account by email. Only available when :e2e feature is enabled.
  Bypasses the email confirmation flow so E2E tests don't need to read from /sent_emails.
  """
  def activate_user(conn, %{"email" => email}) do
    if feature_enabled?(:e2e) do
      case Account.Public.get_user_by_email(email) do
        nil ->
          conn |> put_status(404) |> json(%{error: "User not found: #{email}"})

        %{confirmed_at: confirmed_at} = user when not is_nil(confirmed_at) ->
          json(conn, %{status: "already_confirmed", email: user.email})

        user ->
          now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

          user
          |> Ecto.Changeset.change(%{confirmed_at: now})
          |> Repo.update!()

          json(conn, %{status: "confirmed", email: user.email})
      end
    else
      conn |> put_status(403) |> json(%{error: "E2E not available"})
    end
  end

  def setup(conn, _params) do
    if feature_enabled?(:e2e) do
      case setup_fixtures() do
        {:ok, fixtures} ->
          json(conn, fixtures)

        {:error, reason} ->
          conn
          |> put_status(500)
          |> json(%{error: "Failed to setup fixtures: #{inspect(reason)}"})
      end
    else
      conn
      |> put_status(403)
      |> json(%{error: "E2E setup not available (enable :e2e feature)"})
    end
  end

  defp setup_fixtures do
    # No transaction needed - all operations are idempotent (get_or_create)
    try do
      researcher = get_or_create_researcher()
      researcher_b = get_or_create_researcher_b()
      participant = get_or_create_participant()
      assignment = get_or_create_donate_assignment(researcher)
      pdf_assignment = get_or_create_pdf_assignment(researcher)
      _panl_advert = get_or_create_panl_advert(researcher)
      test_org = get_or_create_e2e_test_org(researcher)
      access = Next.Frameworks.E2E.AccessFixtures.setup(@e2e_password)
      panel = Next.Frameworks.E2E.PanelFixtures.setup(@e2e_password)

      {:ok,
       access
       |> Map.merge(panel)
       |> Map.merge(%{
         researcher_email: researcher.email,
         researcher_password: @e2e_password,
         researcher_b_email: researcher_b.email,
         researcher_b_password: @e2e_password,
         participant_email: participant.email,
         participant_password: @e2e_password,
         donate_assignment_path: assignment_path(assignment),
         donate_project_path: project_path(assignment),
         pdf_assignment_path: assignment_path(pdf_assignment),
         test_org_id: test_org.id
       })}
    rescue
      e -> {:error, Exception.message(e)}
    end
  end

  defp get_or_create_service_user do
    case Account.Public.get_user_by_email(@service_email) do
      nil -> create_service_user()
      user -> user
    end
  end

  defp create_service_user do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    Mica.Factories.insert!(:member, %{
      email: @service_email,
      password: @service_password,
      confirmed_at: now
    })
  end

  defp get_or_create_researcher do
    case Account.Public.get_user_by_email(@researcher_email) do
      nil -> create_researcher()
      user -> ensure_publish_license(user)
    end
  end

  defp ensure_publish_license(user) do
    unless License.Public.active?(user, :publish) do
      {:ok, _} = License.Public.grant(user, :publish, License.Public.end_date(:year_1))
    end

    user
  end

  defp create_researcher do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    Mica.Factories.insert!(:member, %{
      email: @researcher_email,
      password: @e2e_password,
      creator: true,
      confirmed_at: now
    })
    |> ensure_publish_license()
  end

  defp get_or_create_researcher_b do
    case Account.Public.get_user_by_email(@researcher_b_email) do
      nil -> create_researcher_b()
      user -> ensure_publish_license(user)
    end
  end

  defp create_researcher_b do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    Mica.Factories.insert!(:member, %{
      email: @researcher_b_email,
      password: @e2e_password,
      creator: true,
      confirmed_at: now
    })
    |> ensure_publish_license()
  end

  defp get_or_create_participant do
    case Account.Public.get_user_by_email(@participant_email) do
      nil -> create_participant()
      user -> user
    end
  end

  defp create_participant do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    Mica.Factories.insert!(:member, %{
      email: @participant_email,
      password: @e2e_password,
      creator: false,
      confirmed_at: now
    })
  end

  @e2e_org_identifier ["e2e_test_org"]
  @e2e_org_name "E2E Test Org"

  defp get_or_create_e2e_test_org(researcher) do
    org =
      case Org.Public.get_node(@e2e_org_identifier) do
        %Org.NodeModel{} = existing ->
          existing

        nil ->
          Logger.info("[E2E] Creating E2E test org")

          Org.Public.create_node!(
            @e2e_org_identifier,
            [{:en, @e2e_org_name}],
            [{:en, @e2e_org_name}]
          )
      end

    unless researcher in Org.Public.list_owners(org) do
      Org.Public.assign_owner(org, researcher)
      Logger.info("[E2E] Assigned #{researcher.email} as owner of E2E test org")
    end

    org
  end

  defp get_or_create_panl_advert(researcher) do
    case find_e2e_panl_advert() do
      nil -> create_panl_advert(researcher)
      advert -> advert
    end
  end

  defp find_e2e_panl_advert do
    import Ecto.Query

    from(a in Advert.Model,
      join: p in assoc(a, :promotion),
      where: like(p.title, "E2E PaNL%"),
      where: a.status == :online,
      limit: 1
    )
    |> Repo.one()
  end

  defp create_panl_advert(researcher) do
    panl_pool = Pool.Assembly.get_or_create_panl()
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    promotion =
      Mica.Factories.insert!(:promotion, %{title: "E2E PaNL Test Study", director: :advert})

    submission =
      Mica.Factories.insert!(:pool_submission, %{
        pool: panl_pool,
        status: :accepted,
        submitted_at: now
      })

    info =
      Mica.Factories.insert!(:assignment_info, %{
        title: "E2E PaNL Test Study",
        subject_count: 100,
        duration: "5",
        language: :en,
        devices: [:desktop]
      })

    crew = Mica.Factories.insert!(:crew)

    assignment =
      Mica.Factories.insert!(:assignment, %{
        info: info,
        crew: crew,
        status: :online
      })

    advert =
      Mica.Factories.insert!(:advert, %{
        promotion: promotion,
        submission: submission,
        assignment: assignment,
        status: :online
      })

    Mica.Authorization.assign_role(researcher, advert, :owner)
    Logger.info("[E2E] Created published PaNL advert #{advert.id}")
    advert
  end

  @pdf_assignment_title "E2E PDF Rendering"
  @pdf_filename "pdf-viewer.pdf"

  defp get_or_create_pdf_assignment(researcher) do
    import Ecto.Query

    assignment =
      from(a in Assignment.Model,
        join: i in assoc(a, :info),
        where: i.title == ^@pdf_assignment_title,
        limit: 1
      )
      |> Repo.one()

    case assignment do
      nil -> create_pdf_assignment(researcher)
      assignment -> Repo.preload(assignment, Assignment.Model.preload_graph(:down))
    end
  end

  defp create_pdf_assignment(researcher) do
    pdf_ref =
      Mica.Env.app()
      |> Application.app_dir("priv/e2e/#{@pdf_filename}")
      |> Content.Public.store(@pdf_filename)
      |> Content.Public.get_public_url()

    auth_node = Mica.Factories.insert!(:auth_node)
    tool_auth_node = Mica.Factories.insert!(:auth_node, %{parent: auth_node})

    document_tool =
      Mica.Factories.insert!(:document_tool, %{
        name: @pdf_filename,
        ref: pdf_ref,
        director: :assignment,
        auth_node: tool_auth_node
      })

    tool_ref =
      Mica.Factories.insert!(:tool_ref, %{
        document_tool: document_tool,
        special: :download_manual
      })

    workflow = Mica.Factories.insert!(:workflow, %{})

    Mica.Factories.insert!(:workflow_item, %{
      workflow: workflow,
      tool_ref: tool_ref,
      title: "PDF rendering verification",
      position: 0
    })

    info =
      Mica.Factories.insert!(:assignment_info, %{
        title: @pdf_assignment_title,
        subject_count: 100,
        duration: "5",
        language: :en,
        devices: [:desktop]
      })

    assignment =
      Mica.Factories.insert!(:assignment, %{
        info: info,
        affiliate: Mica.Factories.insert!(:affiliate, %{}),
        workflow: workflow,
        auth_node: auth_node,
        special: :data_donation,
        status: :online
      })

    Mica.Authorization.assign_role(researcher, assignment, :owner)

    Repo.preload(assignment, Assignment.Model.preload_graph(:down))
  end

  defp get_or_create_donate_assignment(researcher) do
    # Look for existing E2E assignment by checking for a specific title pattern
    case find_e2e_assignment() do
      nil ->
        create_donate_assignment(researcher)

      assignment ->
        # Ensure assignment has affiliate (may be missing from older fixtures)
        assignment
        |> ensure_affiliate()
        |> ensure_storage(researcher)
    end
  end

  defp ensure_affiliate(%{affiliate_id: nil} = assignment) do
    affiliate = Mica.Factories.insert!(:affiliate, %{})
    ensure_fields(assignment, %{affiliate_id: affiliate.id})
  end

  defp ensure_affiliate(assignment) do
    ensure_fields(assignment, %{})
  end

  defp ensure_fields(assignment, updates) do
    # Ensure special is set for data donation
    updates =
      if assignment.special == nil do
        Map.put(updates, :special, :data_donation)
      else
        updates
      end

    # Update assignment if needed
    assignment =
      if updates == %{} do
        assignment
      else
        assignment
        |> Ecto.Changeset.change(updates)
        |> Repo.update!()
      end

    # Ensure Feldspar tool has valid archive_ref
    assignment = ensure_feldspar_app(assignment)

    assignment |> Repo.preload(Assignment.Model.preload_graph(:down))
  end

  defp ensure_feldspar_app(assignment) do
    assignment = Repo.preload(assignment, workflow: [items: [tool_ref: :feldspar_tool]])

    case assignment do
      %{workflow: %{items: [%{tool_ref: %{feldspar_tool: %{archive_ref: ref} = tool}} | _]}}
      when is_nil(ref) or ref == "" or ref == "e2e-test-app" ->
        # Feldspar tool needs a real archive_ref
        archive_ref = get_or_download_feldspar_app()

        tool
        |> Ecto.Changeset.change(%{archive_ref: archive_ref, archive_name: @feldspar_filename})
        |> Repo.update!()

        Logger.info("[E2E] Updated Feldspar tool #{tool.id} with archive_ref: #{archive_ref}")
        assignment

      _ ->
        # Already has valid archive_ref
        assignment
    end
  end

  # The researcher's project holds the assignment next to its Data card, so a
  # spec can open the donations per participant from the project. An older
  # fixture sat in a loose project node: it moves into a new project; that
  # node's own storage item stays behind unused.
  defp ensure_storage(assignment, researcher) do
    case Repo.get_by(Project.ItemModel, assignment_id: assignment.id) do
      nil -> put_in_project(assignment, researcher)
      item -> ensure_project(item, researcher)
    end

    assignment
  end

  defp ensure_project(%Project.ItemModel{node_id: node_id} = item, researcher) do
    case Project.Public.get_by_root(%Project.NodeModel{id: node_id}) do
      nil -> move_to_project(item, researcher)
      _project -> :ok
    end
  end

  @donate_assignment_title "E2E Auto Donate"

  defp find_e2e_assignment do
    import Ecto.Query

    from(a in Assignment.Model,
      join: i in assoc(a, :info),
      where: i.title == ^@donate_assignment_title,
      limit: 1
    )
    |> Repo.one()
  end

  defp create_donate_assignment(researcher) do
    # Create auth nodes
    auth_node = Mica.Factories.insert!(:auth_node)
    tool_auth_node = Mica.Factories.insert!(:auth_node, %{parent: auth_node})

    # Create affiliate for participant access via /a/ URL
    affiliate = Mica.Factories.insert!(:affiliate, %{})

    # Download and store Feldspar app
    archive_ref = get_or_download_feldspar_app()

    # Create Feldspar tool with the stored app
    feldspar_tool =
      Mica.Factories.insert!(:feldspar_tool, %{
        archive_ref: archive_ref,
        archive_name: @feldspar_filename,
        auth_node: tool_auth_node
      })

    # Create workflow with tool
    tool_ref = Mica.Factories.insert!(:tool_ref, %{feldspar_tool: feldspar_tool})
    workflow = Mica.Factories.insert!(:workflow, %{})

    Mica.Factories.insert!(:workflow_item, %{
      workflow: workflow,
      tool_ref: tool_ref,
      title: "TikTok Data Donation",
      position: 0
    })

    # Create assignment info
    info =
      Mica.Factories.insert!(:assignment_info, %{
        title: @donate_assignment_title,
        subject_count: 100,
        duration: "10",
        language: :en,
        devices: [:desktop]
      })

    # Create crew and assignment
    crew = Mica.Factories.insert!(:crew)

    assignment =
      Mica.Factories.insert!(:assignment, %{
        info: info,
        affiliate: affiliate,
        workflow: workflow,
        crew: crew,
        auth_node: auth_node,
        special: :data_donation,
        status: :online
      })

    # Grant researcher owner role
    Mica.Authorization.assign_role(researcher, assignment, :owner)

    put_in_project(assignment, researcher)

    assignment |> Repo.preload(Assignment.Model.preload_graph(:down))
  end

  @donate_project_name "E2E Donate"

  # A project as the researcher makes it, with its storage endpoint (the Data
  # card), and the assignment in its root node.
  defp put_in_project(assignment, researcher) do
    %{root_id: root_id} = create_donate_project(researcher)

    Mica.Factories.insert!(:project_item, %{
      name: "e2e_assignment_item",
      project_path: [],
      node_id: root_id,
      assignment_id: assignment.id
    })
  end

  defp move_to_project(item, researcher) do
    %{root_id: root_id} = create_donate_project(researcher)
    item |> Ecto.Changeset.change(node_id: root_id) |> Repo.update!()
  end

  defp create_donate_project(researcher) do
    {:ok, %{project: project}} = Project.Assembly.create(@donate_project_name, researcher, :empty)
    Logger.info("[E2E] Created project #{project.id} for the donate assignment")
    project
  end

  defp project_path(%Assignment.Model{} = assignment) do
    %{node_id: node_id} = Repo.get_by!(Project.ItemModel, assignment_id: assignment.id)
    "/project/node/#{node_id}"
  end

  defp assignment_path(%Assignment.Model{} = assignment) do
    Affiliate.Public.url_for_resource(assignment)
    |> URI.parse()
    |> Map.get(:path)
  end

  # Feldspar app download and storage

  defp get_or_download_feldspar_app do
    # Check if we already have an E2E Feldspar app stored
    case find_e2e_feldspar_tool() do
      %{archive_ref: archive_ref} when is_binary(archive_ref) and archive_ref != "" ->
        Logger.info("[E2E] Reusing existing Feldspar app: #{archive_ref}")
        archive_ref

      _ ->
        Logger.info("[E2E] Downloading Feldspar app from GitHub...")
        download_and_store_feldspar_app()
    end
  end

  defp find_e2e_feldspar_tool do
    import Ecto.Query

    from(t in Feldspar.ToolModel,
      where: t.archive_name == ^@feldspar_filename,
      limit: 1
    )
    |> Repo.one()
  end

  defp download_and_store_feldspar_app do
    # Download zip from GitHub
    temp_path = Path.join(System.tmp_dir!(), @feldspar_filename)

    case download_file(@feldspar_release_url, temp_path) do
      :ok ->
        # Store using Feldspar storage backend
        folder = Feldspar.Public.store(temp_path, @feldspar_filename)
        archive_ref = Feldspar.Public.get_public_url(folder)

        # Clean up temp file
        File.rm(temp_path)

        Logger.info("[E2E] Feldspar app stored at: #{archive_ref}")
        archive_ref

      {:error, reason} ->
        File.rm(temp_path)
        raise "Failed to download Feldspar app: #{inspect(reason)}"
    end
  end

  defp download_file(url, dest_path) do
    Logger.info("[E2E] Downloading #{url}")

    case HTTPoison.get(url, [], follow_redirect: true, max_redirect: 5) do
      {:ok, %{status_code: 200, body: body}} ->
        File.write!(dest_path, body)
        :ok

      {:ok, %{status_code: status}} ->
        {:error, "HTTP #{status}"}

      {:error, reason} ->
        {:error, reason}
    end
  end
end
