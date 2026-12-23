# `Next.Frameworks.E2E.DonateProject`
[🔗](https://github.com/eyra/mono/blob/main/next/systems/e2e/donate_project.ex#L1)

The project of the E2E donate assignment: a project of the E2E researcher, as
they would make it, with the assignment in its root next to its storage
endpoint (the Data card). Donations go to that endpoint, and the donate spec
opens the Data card to find the participant.

Older fixtures had the assignment in a loose project node. `ensure!/2` moves
it into a new project once; that node's own storage item stays behind unused.
A project the researcher no longer owns (deleted on the Projects page) is
replaced the same way.

# `ensure!`

Puts `assignment` in a project `researcher` owns, unless it is; returns the project's path.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
