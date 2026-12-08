defmodule Systems.Audience do
  @moduledoc """
  Who something is for: a list of conditions on the user, which all must hold.

  Templates and project item types hold an Audience, for instance to say who may
  choose them in a project's create dialog. The dialog and the server ask the
  same question, `allows?/2`.

  An Audience is declared in code, as a value returned by its holder, so nothing
  is stored:

      Systems.Audience.everyone()
      Systems.Audience.pool_member(:citizens)

  A condition is data:

    * `{:pool_member, slug}`: the user is on the researcher list of the pool
      whose name gives that slug in the organisation whose identifier is
      `[slug]` (`Systems.Pool.Public.get_by_org_slug/1`). A pool that isn't
      found lets no one in, and neither does an archived pool or a pool in an
      archived organisation.
  """

  alias Systems.Account
  alias Systems.Pool

  @type condition :: {:pool_member, atom()}
  @type t :: %__MODULE__{conditions: [condition()]}

  defstruct conditions: []

  @doc "The Audience without conditions: it lets everyone in."
  @spec everyone() :: t()
  def everyone, do: %__MODULE__{}

  @doc "The Audience of the researchers on the list of the pool with `slug`."
  @spec pool_member(atom()) :: t()
  def pool_member(slug) when is_atom(slug), do: %__MODULE__{conditions: [{:pool_member, slug}]}

  @doc """
  Whether `user` meets every condition of `audience`. A visitor without an
  account (`nil`) is in no Audience, also not in `everyone/0`'s.
  """
  @spec allows?(t(), Account.User.t() | nil) :: boolean()
  def allows?(%__MODULE__{}, nil), do: false

  def allows?(%__MODULE__{conditions: conditions}, %Account.User{} = user) do
    Enum.all?(conditions, &holds?(&1, user))
  end

  defp holds?({:pool_member, slug}, user), do: Pool.Public.researcher?(slug, user)
end
