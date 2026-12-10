defmodule Systems.Feldspar.AppView do
  use MicaWeb, :live_component_fabric

  @impl true
  def update(%{key: key, url: url, locale: locale} = params, socket) do
    upload_context = Map.get(params, :upload_context, %{})

    {:ok,
     socket
     |> assign(
       key: key,
       url: url,
       locale: locale,
       upload_context: upload_context,
       attempt_id: Map.get(params, :attempt_id),
       participant_task: Map.get(params, :participant_task),
       fill: Map.get(params, :fill, false)
     )}
  end

  # With `fill` the iframe fills its container (a modal body) and the app lays itself out;
  # without it the app sets the iframe's height through its resize messages.
  @impl true
  def render(assigns) do
    ~H"""
      <div class={"feldspar-tool #{if @fill, do: "h-full", else: "lg:px-4 lg:pb-4"}"}>
        <%!-- Ensure that updates don't alter the hierarchy in front of the iframe.
        Changing the preceding siblings of the iframe would result in a reload of the iframe
        due to Morphdom (https://github.com/patrick-steele-idem/morphdom/issues/200).
          --%>
        <div phx-update="ignore" id={@key} phx-hook="FeldsparApp"
          class={if @fill, do: "h-full"}
          data-fill={@fill}
          data-locale={@locale}
          data-src={@url}
          data-attempt-id={@attempt_id}
          data-participant-task={@participant_task}
          data-upload-context={Jason.encode!(@upload_context)}>
          <iframe class={"w-full outline-none #{if @fill, do: "block h-full"}"} allow="microphone"></iframe>
        </div>
      </div>
    """
  end
end
