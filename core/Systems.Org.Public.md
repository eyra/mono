# `Systems.Org.Public`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/org/_public.ex#L1)

# `add_member`

Assigns the :member role to a user for the given organisation and records
who added them (`Org.MembershipModel`). Adding a member twice changes nothing.
Auth roles are the source of truth for membership (Option C pattern): a
membership record left open after the role was removed some other way (older
code during a rolling deploy, a rollback) is closed before the new one starts.

# `add_user`

# `archive`

Archives an organisation node and clears its AddDomainMembers NextAction
for everyone who has it: an archived organisation takes no new members.

# `assign_owner`

Assigns the :owner role to a user for the given organisation and
immediately syncs the AddDomainMembers NextAction so the new owner
sees outstanding domain-matched users on their next admin visit
without waiting for a registration event.

# `auth_module`

# `can_manage?`

Returns true when the user is allowed to manage the given organisation
(members, settings, domain-matched actions). Mirrors the access rule
used by the UI: system admins can manage any org; org owners can
manage their own.

Use this at event-handler boundaries to defend against stale LiveView
sessions where a user's role was revoked while the page was still open.

# `clear_domain_match_next_action`

Clears the AddDomainMembers NextAction for a user on a given org.
Used when revoking the :owner role so the action disappears
immediately instead of lingering until the next sync pass.

# `create_link!`

# `create_node`

# `create_node!`

# `create_node!`

# `delete_user`

# `find_domain_matched_users`

Finds platform users whose email matches org domains but aren't already members.
Returns users that could be suggested for membership based on email domain matching.

# `get_link`

# `get_node`

# `get_node!`

# `get_research_institute_membership`

The user's oldest current membership (`Org.MembershipModel`) of a research
institute, counted as `list_research_institutes/2` does, or `nil` when the
user is a member of none.

# `list_all_nodes`

Lists all nodes including archived ones. Use sparingly.

# `list_archived_nodes`

Lists only archived organisation nodes.

# `list_members`

Lists all users with the :member role for the given organisation.
Auth roles are the source of truth for membership (Option C pattern).

# `list_memberships`

The members of the organisation as `%{user: user, added_at: added_at,
added_by: user | nil}` maps, with their profiles preloaded.

`added_at` is the moment the `:member` role was granted on the org's
auth_node. `added_by` comes from the member's current
`Org.MembershipModel`; it is `nil` for members added before memberships
were recorded, or added by no one in particular (a seed, a script).

# `list_nodes`

# `list_nodes`

# `list_orgs`

Lists all organisations where the user has the :owner role.

# `list_owners`

Lists all users with the :owner role for the given organisation.

# `list_research_institutes`

The research institutes the user is a member of: organisations with the
research-institute mark, not archived, on which the user has the `:member`
role. Owners who aren't members aren't counted.

# `mark_research_institute`

Marks the organisation as a research institute, or removes the mark, and
records who did it and when. Only system admins may; anyone else gets
`{:error, :forbidden}`.

# `member?`

Checks if a user is a member of the given organisation: has its `:member` role, in one
query.

# `owns_any?`

Checks if the user owns any organisations.

# `print_auth_roles`

# `remove_member`

Revokes the :member role from a user for the given organisation and records
who removed them and when on the current `Org.MembershipModel`.
Auth roles are the source of truth for membership (Option C pattern).

# `restore`

Restores an archived organisation node and syncs the AddDomainMembers
NextAction of its owners. System admins get theirs on their next admin visit
(`sync_all_domain_match_next_actions/1`).

# `revoke_owner`

Revokes the :owner role from a user for the given organisation and
clears their AddDomainMembers NextAction for this org, since they
are no longer responsible for adding domain-matched members here.

# `sync_all_domain_match_next_actions`

Syncs NextActions for a specific user across relevant orgs.
For system admins: syncs all orgs.
For org owners: syncs only orgs they own.
Used as a fallback when opening admin pages.

# `sync_domain_match_next_action`

Syncs the NextAction for domain-matched users.
Creates the action if domain-matched users exist and the organisation isn't
archived, clears it otherwise.

# `sync_next_actions_for_new_user`

Syncs NextActions for all org owners when a new user registers.
Finds orgs whose domains match the user's email and notifies their owners.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
