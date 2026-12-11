defmodule Systems.Pool.MemberSelector do
  @moduledoc """
  The Audience condition `{:pool_member, slug}`: the user is on the researcher list of
  the pool whose name gives that slug in the organisation whose identifier is `[slug]`
  (`Systems.Pool.Public.get_by_org_slug/1`). A pool that isn't found lets no one in, and
  neither does an archived pool or a pool in an archived organisation.
  """
  @behaviour Frameworks.Audience.Selector

  alias Systems.Pool

  @impl true
  def name, do: :pool_member

  @impl true
  def holds?(slug, user) when is_atom(slug), do: Pool.Public.researcher?(slug, user)
  def holds?(_arg, _user), do: false
end
