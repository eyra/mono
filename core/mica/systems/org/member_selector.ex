defmodule Systems.Org.MemberSelector do
  @moduledoc """
  The Audience condition `{:org_member, slug}`: the user is a member of the organisation
  whose identifier is `[slug]`; being its owner isn't enough. An organisation that isn't
  found, or is archived, lets no one in. The identifier is unique and only system admins
  change it, so no one else can make their organisation match, also not by its name.
  """
  @behaviour Frameworks.Audience.Selector

  alias Systems.Org

  @impl true
  def name, do: :org_member

  @impl true
  def holds?(slug, user) when is_atom(slug) do
    case Org.Public.get_node([Atom.to_string(slug)]) do
      %Org.NodeModel{archived_at: nil} = org -> Org.Public.member?(org, user)
      _ -> false
    end
  end

  def holds?(_arg, _user), do: false
end
