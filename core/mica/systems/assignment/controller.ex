defmodule Systems.Assignment.Controller do
  use MicaWeb,
      {:controller,
       [formats: [:html, :json], layouts: [html: MicaWeb.Layouts], namespace: MicaWeb]}

  import Frameworks.Utility.List, only: [append: 2, append_if: 3]
  import Systems.Assignment.Private, only: [task_identifier: 3, no_consent?: 2]

  alias MicaWeb.UI.Timestamp
  alias Frameworks.Concept
  alias Frameworks.Utility.ZipDownload
  alias Systems.Assignment
  alias Systems.Crew
  alias Systems.Workflow

  @progress_header_participant dgettext("eyra-assignment", "progress.header.participant")
  @progress_header_consent dgettext("eyra-assignment", "progress.header.consent")
  @progress_not_applicable dgettext("eyra-assignment", "progress.not.applicable")
  @progress_yes dgettext("eyra-assignment", "progress.yes")
  @progress_no dgettext("eyra-assignment", "progress.no")

  def callback(%{assigns: %{current_user: user}} = conn, %{"workflow_item_id" => item_id}) do
    case Workflow.Public.get_item(String.to_integer(item_id)) do
      %Workflow.ItemModel{} = item -> callback(conn, user, item)
      nil -> Assignment.ErrorHTML.task_unavailable(conn)
    end
  end

  defp callback(conn, user, %Workflow.ItemModel{workflow_id: workflow_id} = item) do
    %{id: id, crew: crew} =
      assignment = Assignment.Public.get_by(:workflow_id, workflow_id, [:crew])

    with %Crew.MemberModel{} = member <- Crew.Public.get_member(crew, user),
         identifier = task_identifier(assignment, item, member),
         %Crew.TaskModel{} = task <- Crew.Public.get_task(crew, identifier) do
      Crew.Public.complete_task!(task)

      # Small delay to allow modal to close before redirect completes
      Process.sleep(100)

      conn
      |> redirect(to: ~m"/assignment/#{id}")
    else
      nil -> Assignment.ErrorHTML.participant_task_unavailable(conn)
    end
  end

  def invite(conn, %{"id" => id}), do: participate(conn, id)

  def apply(conn, %{"id" => id}), do: participate(conn, id)

  def join(conn, %{"id" => id}), do: participate(conn, id)

  defp participate(conn, id) when is_binary(id) do
    case Assignment.Public.get(String.to_integer(id), [:crew]) do
      %Assignment.Model{} = assignment -> participate(conn, assignment)
      nil -> service_unavailable(conn)
    end
  end

  defp participate(conn, %Assignment.Model{} = assignment) do
    cond do
      offline?(assignment) ->
        Assignment.ErrorHTML.unavailable(conn)

      full?(assignment) and not returning_participant?(conn, assignment) ->
        Assignment.ErrorHTML.full(conn)

      true ->
        start_participant(conn, assignment)
    end
  end

  def export_setup(conn, %{"id" => id}) do
    assignment =
      Assignment.Public.get!(String.to_integer(id), Assignment.SetupExporter.preload_graph())

    if authorized?(conn, assignment) do
      branch_name = branch_name(conn, id)
      export_setup(conn, assignment, branch_name, export_folder(branch_name))
    else
      forbidden(conn)
    end
  end

  defp export_setup(conn, assignment, branch_name, folder) do
    case Assignment.SetupExporter.stream(assignment, branch_name, folder) do
      {:ok, stream} ->
        ZipDownload.send_chunked(stream, conn, "#{export_name(branch_name)}.zip")

      {:error, :invalid_manifest} ->
        service_unavailable(conn)
    end
  end

  def export_progress(conn, %{"id" => id}) do
    assignment =
      Assignment.Public.get!(String.to_integer(id), Assignment.Model.preload_graph(:down))

    if authorized?(conn, assignment) do
      export_progress(conn, assignment, "#{export_name(branch_name(conn, id), "progress")}.csv")
    else
      forbidden(conn)
    end
  end

  defp export_progress(conn, assignment, filename) do
    conn
    |> put_resp_content_type("text/csv")
    |> put_resp_header("content-disposition", "attachment; filename=\"#{filename}\"")
    |> send_resp(200, progress_csv_data(assignment))
  end

  defp export_name(branch_name, infix \\ nil) do
    date = Timestamp.now() |> Timestamp.format_date_short!()

    [branch_name, infix, date]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(" ")
    |> Slug.slugify(separator: ?_)
  end

  defp export_folder(branch_name), do: Slug.slugify(branch_name, separator: ?_) || "study"

  defp branch_name(%{assigns: %{branch: branch}}, _id) when not is_nil(branch),
    do: Concept.Branch.name(branch, :self)

  defp branch_name(_conn, id), do: "assignment_#{id}"

  defp authorized?(%{assigns: %{current_user: user}}, %Assignment.Model{} = assignment),
    do: Mica.Authorization.can_access?(user, assignment, Assignment.ContentPage)

  defp forbidden(conn) do
    conn
    |> put_status(:forbidden)
    |> put_view(html: MicaWeb.ErrorHTML)
    |> render(:"403")
  end

  def progress_csv_data(%Assignment.Model{workflow: workflow} = assignment) do
    workflow_items = Workflow.Public.list_items(workflow)
    signatures = Assignment.Public.list_signatures(assignment)
    show_consent? = show_consent?(assignment, signatures)

    headers = progress_headers(workflow_items, show_consent?)
    participants = Assignment.Public.list_participants(assignment)

    progress_csv_data(
      assignment,
      headers,
      participants,
      workflow_items,
      signatures,
      show_consent?
    )
  end

  def progress_csv_data(
        assignment,
        headers,
        participants,
        workflow_items,
        signatures,
        show_consent?
      ) do
    participants
    |> Enum.map(
      &participant_progress(
        assignment,
        workflow_items,
        &1,
        participant_id(&1),
        consent(&1, signatures, show_consent?)
      )
    )
    |> CSV.encode(headers: headers)
    |> Enum.to_list()
  end

  def progress_headers(workflow_items, show_consent?) do
    # define headers to preserve order
    [@progress_header_participant]
    |> append_if(@progress_header_consent, show_consent?)
    |> append(Enum.map(workflow_items, & &1.title))
  end

  defp show_consent?(_assignment, [_ | _] = _signatures), do: true

  defp show_consent?(assignment, _signatures), do: Assignment.Model.consent_on?(assignment)

  defp consent(%{user_id: user_id}, signatures, show_consent?) do
    if show_consent? do
      {:include, Enum.any?(signatures, &(&1 == user_id))}
    else
      :exclude
    end
  end

  defp participant_id(%{public_id: public_id, external_id: external_id}) do
    if external_id do
      external_id
    else
      public_id
    end
  end

  defp participant_progress(
         %Assignment.Model{} = assignment,
         workflow_items,
         %{user_id: user_id, member_id: member_id},
         participant_id,
         consent
       ) do
    base =
      case consent do
        {:include, signature?} ->
          %{
            @progress_header_participant => "#{participant_id}",
            @progress_header_consent => consent_value(assignment, user_id, signature?)
          }

        :exclude ->
          %{@progress_header_participant => "#{participant_id}"}
      end

    workflow_items
    |> Enum.map(&task_status(assignment, &1, task_identifier(assignment, &1, member_id)))
    |> Enum.reduce(base, fn map, acc -> Map.merge(acc, map) end)
  end

  defp consent_value(%Assignment.Model{} = assignment, user_id, signature?) do
    cond do
      signature? ->
        @progress_yes

      no_consent?(assignment, user_id) ->
        @progress_no

      true ->
        @progress_not_applicable
    end
  end

  defp task_status(
         %Assignment.Model{crew: crew},
         %Workflow.ItemModel{title: workflow_title},
         task_identifier
       ) do
    status_value =
      case Crew.Public.get_task(crew, task_identifier) do
        %{started_at: nil} -> @progress_not_applicable
        %{status: status} -> Crew.TaskStatus.translate(status)
        _ -> @progress_not_applicable
      end

    %{workflow_title => status_value}
  end

  defp offline?(%{status: status}) do
    status != :online
  end

  defp full?(%Assignment.Model{} = assignment) do
    not Assignment.Public.has_budget_capacity?(assignment)
  end

  defp returning_participant?(%{assigns: %{current_user: user}}, %Assignment.Model{} = assignment) do
    Assignment.Public.member?(assignment, user)
  end

  defp service_unavailable(conn) do
    conn
    |> put_status(:service_unavailable)
    |> put_view(html: MicaWeb.ErrorHTML)
    |> render(:"503")
  end

  defp start_participant(conn, %{id: id} = assignment) do
    conn
    |> authorize_user(assignment)
    |> add_panel_info(assignment)
    |> redirect(to: ~m"/assignment/#{id}")
  end

  defp add_panel_info(%{assigns: %{current_user: user}} = conn, assignment) do
    {:ok, participant} = Assignment.Public.participant_id(assignment, user)

    panel_info = %{
      panel: :next,
      redirect_url: nil,
      participant: participant
    }

    conn |> put_session(:panel_info, panel_info)
  end

  defp authorize_user(%{assigns: %{current_user: user}} = conn, %Assignment.Model{} = assignment) do
    Assignment.Public.add_participant!(assignment, user)
    conn
  end
end
