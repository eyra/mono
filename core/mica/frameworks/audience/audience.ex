defmodule Frameworks.Audience do
  @moduledoc """
  Who something is for: a list of conditions on the user, which all must hold.

  Templates and project item types hold an Audience, for instance to say who may
  choose them in a project's create dialog. The dialog and the server ask the
  same question, `allows?/2`.

  An Audience is declared in code, as a value returned by its holder, so nothing
  is stored. A condition is `{selector, arg}`: the name of a
  `Frameworks.Audience.Selector` and what it takes:

      Frameworks.Audience.everyone()
      Frameworks.Audience.new(pool_member: :citizens)
      Frameworks.Audience.new(identity_provider: :surfconext)
      Frameworks.Audience.new(org_member: :uva)

  Audience only knows the mechanism. What a condition means belongs to the system
  that offers its selector (`c:Mica.System.audience_selectors/0`), such as Pool's
  `pool_member`, Account's `identity_provider` and Org's `org_member`. A condition
  whose selector the SaaS doesn't offer lets no one in and is logged as an error.
  """

  require Logger

  @type condition :: {atom(), term()}
  @type t :: %__MODULE__{conditions: [condition()]}

  defstruct conditions: []

  @doc "The Audience without conditions: it lets everyone in."
  @spec everyone() :: t()
  def everyone, do: %__MODULE__{}

  @doc "The Audience whose `conditions` (`{selector, arg}`) all must hold."
  @spec new([condition()]) :: t()
  def new(conditions) when is_list(conditions) do
    unless Enum.all?(conditions, &match?({selector, _arg} when is_atom(selector), &1)) do
      raise ArgumentError,
            "an Audience condition is {selector, arg}, the selector an atom: #{inspect(conditions)}"
    end

    %__MODULE__{conditions: conditions}
  end

  @doc "The Audience of the researchers on the list of the pool with `slug`."
  @spec pool_member(atom()) :: t()
  def pool_member(slug) when is_atom(slug), do: new(pool_member: slug)

  @doc "The Audience of the users whose account is linked to the sign-in method `method`."
  @spec identity_provider(atom()) :: t()
  def identity_provider(method) when is_atom(method), do: new(identity_provider: method)

  @doc "The Audience of the members of the organisation whose identifier is `[slug]`."
  @spec org_member(atom()) :: t()
  def org_member(slug) when is_atom(slug), do: new(org_member: slug)

  @doc "The selectors `audience` names that the SaaS doesn't offer."
  @spec unknown_selectors(t()) :: [atom()]
  def unknown_selectors(%__MODULE__{conditions: conditions}) do
    selectors = Mica.SaaS.audience_selectors()
    for {name, _arg} <- conditions, not Map.has_key?(selectors, name), uniq: true, do: name
  end

  @doc """
  Whether `user` meets every condition of `audience`. A visitor without an
  account (`nil`) is in no Audience, also not in `everyone/0`'s.
  """
  @spec allows?(t(), struct() | nil) :: boolean()
  def allows?(%__MODULE__{}, nil), do: false

  def allows?(%__MODULE__{conditions: conditions}, user) do
    selectors = Mica.SaaS.audience_selectors()
    Enum.all?(conditions, &holds?(&1, user, selectors))
  end

  defp holds?({name, arg}, user, selectors) do
    case Map.fetch(selectors, name) do
      {:ok, selector} ->
        selector.holds?(arg, user)

      :error ->
        Logger.error("[Audience] no selector #{inspect(name)}: the condition lets no one in")
        false
    end
  end
end
