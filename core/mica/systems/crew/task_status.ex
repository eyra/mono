defmodule Systems.Crew.TaskStatus do
  use Mica.Enums.Base,
      {:crew_task_status, [:pending, :completed, :accepted, :rejected, :unavailable]}

  # :unavailable ended without completion (an Alliance couldn't let the participant take
  # it), so it is not finished: a required task in that state never completes a
  # participation, and so earns no reward.
  def finished_states, do: [:completed, :accepted, :rejected]
end
