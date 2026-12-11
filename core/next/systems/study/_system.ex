defmodule Next.Systems.Study.System do
  @moduledoc """
  Study templates for questionnaires at a survey host (UC-SENSE-11): one study
  template per audience, all with the same settings (`Next.Systems.Study.Template`).
  """
  use Mica.System

  alias Next.Systems.Study

  def assignment_templates, do: [Study.CenterdataTemplate, Study.EyraTemplate]
end
