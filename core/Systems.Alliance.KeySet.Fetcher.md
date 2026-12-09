# `Systems.Alliance.KeySet.Fetcher`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/alliance/key_set.ex#L171)

Runs `KeySet.refresh/2` one at a time per Alliance on this node. A caller asks for a
refresh and waits for it; one that asks while that Alliance's refresh runs waits for the
same one, and every waiting caller gets its keys the moment it ends.

# `child_spec`

Returns a specification to start this module under a supervisor.

See `Supervisor`.

# `refresh`

The keys after a refresh of `url`'s set, once it ends.

# `refresh_later`

Starts a refresh of `url`'s set, unless one runs, without waiting for it.

# `start_link`

---

*Consult [api-reference.md](api-reference.md) for complete listing*
