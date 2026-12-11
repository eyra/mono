# 0004. Integrate panels and survey hosts through one Next-defined contract

## Context

Outside parties bring participants and questionnaires to Next assignments, on the web and in the mobile app. They play two roles: a **panel** owns a pool of research participants, and a **survey host** runs the questionnaire software they fill in. Centerdata plays both — the LISS panel and its survey software Quest — and is the first partner; others will follow, and some are only a panel. Each integration needs the same things: enrolling members on an assignment, optionally signing them in through the panel, starting a questionnaire at the survey host, and learning that the participant finished it.

The June 2026 [Centerdata design briefing](../centerdata/design-briefing.md) proposed a signed launch token from Next and a signed result back. In December 2026 Centerdata offered a different mechanism: Next keeps the access token from the member's Centerdata sign-in and calls Centerdata's API with it to list questionnaires and start one. That raised the question whether Next integrates each partner on the partner's terms, or every partner on one set of terms.

## Decision

Next defines one provider-neutral [integration contract for panels and survey hosts](../../panels/contract.md), and every partner implements its role in it. Since 11 December 2026 its external rules (sign-in, launch, result, keys) are the [specification in eyra/reference `spec/`](https://github.com/eyra/reference/blob/master/spec/README.md), with conformance tests and reference backends; `contract.md` keeps Next's side, including enrollment:

- a **panel** with its own OpenID Connect sign-in exports a CSV enrollment keyed on the `sub` it issues (panels without their own sign-in are outside this contract);
- a **survey host** verifies a launch token signed by Next against Next's published keys, and returns a result token signed with its own asymmetric key, by redirect and recommended by webhook.

How a partner implements its side is its own business. Next calls no partner-specific API and keeps no partner credentials beyond its OpenID Connect client.

Next provides a reference survey host that implements the survey host's side of the contract: in its own tests, and, with an identity provider, in [eyra/reference](https://github.com/eyra/reference).

Centerdata is the contract's first implementer, in both roles.

## Consequences

- **One implementation in Next, for every partner.** Adding a panel or a survey host is registration, not code. The questionnaire task, launch and result handling are generic and belong in Mica; no partner name appears in them.
- **Next controls its own interface.** Changes to the contract are Eyra's to version: since December 2026 they land in eyra/reference `spec/` first, with their conformance tests, and Next follows. A partner can change its internals — its survey software, its own APIs — without breaking Next or coordinating with Eyra.
- **Next holds no member credentials of a partner.** A breach of Next cannot be used against a partner's APIs. Each side keeps only its own private key and publishes the public one; revoking trust is a key rotation.
- **Starting a questionnaire doesn't depend on when the member signed in.** It works weeks after sign-in.
- **A survey host is also its members' identity provider.** It gets back only the `sub` its own sign-in issued, so it never learns anyone else's identifiers. In Next's code it is an Alliance (`Systems.Alliance.Model`, introduced by issue 5, mono#2151) of the panel's organisation, holding launch URL, audience, issuer and result keys; survey tools that aren't a panel, such as Qualtrics, stay plain Alliances with an unsigned link.
- **A member is their `sub`, not their email.** Members are found by the panel's `sub` and enrolled by member ID; an email may be shared (a family), so Next stores `<name>+<sub>@<domain>`. When that address is already used by another account, Next refuses the sign-in with a support reference instead of linking the accounts.
- **Who may act for a panel follows from the audience of its study template**: only the panel's organisation creates its assignments and imports its members.
- **Completion is part of the contract.** Next learns the result on return and, through the webhook, also when the participant never returns; the task's state, reporting and any reward follow from it.
- **One conformance test.** The conformance tests in eyra/reference check every survey host and identity provider against the specification, and Next's own tests run against its reference survey host.
- **Each survey host builds a little once.** Verifying a JWT, redirecting, and signing a result are a few lines with a standard library in any language, plus a key pair whose public half Next gets as a published key set or at registration. Partners familiar with LTI launches or with entry and exit redirects in market research will recognise the shape.
- Next must run a signing key with rotation, publish its key set at `/.well-known/jwks.json`, and maintain the reference survey host.
- Survey tools that can't implement the contract can still be linked through Next's unsigned questionnaire task, without the contract's guarantees.

## Alternatives considered

### Use each partner's own API with the member's access token

Centerdata's December 2026 proposal. Rejected:

- every partner would need its own adapter in Next, and a partner's API change would break Next;
- it works only for partners that are also an identity provider for Next;
- Next would store a bearer token per member that grants more than starting a questionnaire;
- the token expires while the Next session continues, so members would have to sign in at the partner again, inside the app's browser, before starting;
- the proposed start URL carries the access token in the query string, where it ends up in browser history and server logs ([RFC 9700](https://datatracker.ietf.org/doc/html/rfc9700) forbids that);
- it defines no way for Next to learn that the participant finished.

### Next calls each survey host server to server

Next would ask the host, with client credentials, for a personal start link and later for the participant's status. Rejected: it still needs an adapter and credentials per host in Next, and asks every host to build an API in Next's shape, which few have. Its one benefit, an authenticated way to learn the result, the webhook already provides. A status query stays possible as a later [extension](https://github.com/eyra/reference/blob/master/spec/5-extensions.md#51-status-query) of the contract.

### Launch by form `POST`

Deferred. Posting the launch token from an auto-submitting form keeps it out of logs, history and `Referer` headers. But the token is single-use and expires in 60 seconds, so a logged token can't be replayed, and the contract has the host remove it from the URL and send no referrer, which keeps the `sub` it shows from spreading. `GET` is simplest for a host to build. Form `POST` stays a possible per-host [extension](https://github.com/eyra/reference/blob/master/spec/5-extensions.md#52-launch-by-form-post).

### Shared-secret signing of results (`HS256`)

Rejected. A `completed` result completes the task, and rewards and payouts follow from it. With a shared secret, Next would hold a key that can sign results: anyone who obtains it from Next could forge a completion for any participant, and every rotation needs coordinating with the host. With asymmetric signing Next holds only public keys, so a breach of Next can't produce a valid result. The usual reason for shared secrets, hosts that can't publish a key set, is met by registering the host's public keys directly.

### A reference panel instead of a reference survey host

Rejected. A panel's runtime role ends at enrollment and sign-in; launch and result are between Next and the survey host. Panels without survey software need a survey host, not a panel implementation.

### Re-authenticate the member at the panel on every launch

Rejected, as in the June briefing: the member just signed in, and a second sign-in inside the app's browser is fragile.
