defmodule Systems.Alliance.Presenter do
  use Frameworks.Concept.Presenter

  alias Systems.{
    Alliance,
    Assignment
  }

  @impl true
  def view_model(Alliance.CallbackPage, tool, assigns) do
    Assignment.Presenter.view_model(Alliance.CallbackPage, tool, assigns)
  end

  @impl true
  def view_model(page, model, assigns) do
    builder(page).view_model(model, assigns)
  end
end
