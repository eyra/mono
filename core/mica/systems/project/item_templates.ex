defmodule Systems.Project.ItemTemplates do
  use Mica.Enums.Base,
      {:project_item_templates,
       [:paper_screening, :benchmark_challenge, :data_donation, :questionnaire]}

  use Mica.FeatureFlags

  alias Systems.Assignment
  alias Frameworks.Audience

  @doc "Name of a built-in template or of an assignment template added by the SaaS."
  def name(template) do
    if contains(template) do
      translate(template)
    else
      Assignment.TemplateExtension.title(template)
    end
  end

  @doc """
  Selector labels of the templates `user` may choose (`allowed?/2`): the built-in
  ones, then the ones the SaaS adds.
  """
  def labels_for(user) do
    built_in = Enum.filter(values(), &allowed?(&1, user))

    extensions =
      for module <- Assignment.TemplateExtension.all(), allowed?(module.id(), user) do
        %{id: module.id(), value: name(module.id()), active: false}
      end

    labels(:empty, built_in) ++ extensions
  end

  @doc """
  Whether `user` may choose `template` and create an item from it. The create
  dialog and `Systems.Project.Assembly.create_item/4` both ask this. An unknown
  template is allowed for no one.
  """
  def allowed?(template, user) when is_atom(template) do
    known?(template) and allowed?(enabled?(template), audience(template), user)
  end

  @doc """
  The rule for one entry of the create dialog: its feature flag is on and its
  Audience allows `user`.
  """
  def allowed?(enabled?, %Audience{} = audience, user) when is_boolean(enabled?) do
    enabled? and Audience.allows?(audience, user)
  end

  defp known?(template),
    do: contains(template) or Assignment.TemplateExtension.get(template) != nil

  defp enabled?(:questionnaire), do: feature_enabled?(:panl)
  defp enabled?(:paper_screening), do: feature_enabled?(:onyx)

  defp enabled?(template) do
    case Assignment.TemplateExtension.get(template) do
      nil -> true
      module -> module.enabled?()
    end
  end

  defp audience(template) do
    template |> Assignment.Private.get_template() |> Assignment.Template.audience()
  end
end
