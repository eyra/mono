defmodule Systems.Crew.TaskStatus do
  use Mica.Enums.Base,
      {:crew_task_status, [:pending, :completed, :accepted, :rejected, :unavailable]}

  # :unavailable ended without completion: the survey host couldn't let the participant
  # take it (screened out, a closed questionnaire). It counts as finished, so the
  # participant carries on with the other tasks and finishes the assignment normally.
  def finished_states, do: [:completed, :accepted, :rejected, :unavailable]
end
