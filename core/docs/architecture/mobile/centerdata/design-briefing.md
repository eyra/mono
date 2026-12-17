# Next ↔ Centerdata integration — design briefing

**Status:** Draft v0.2 — for review with Centerdata (Edwin de Vet, Sebastiaan Pennings, Arnoud Wijnant)
**Author:** Eyra (Melle Lieuwes)
**Date:** 2026-12-02 (v0.1: 2026-06-10)
**Related:** Flux issue [#9972520910](https://app.basecamp.com/5734045/buckets/35926565/todos/9972520910) · Epic [Sense: Mobile App Foundation](https://app.basecamp.com/5734045/buckets/35926565/todos/9972206969) · [Integration contract for panels and survey hosts](../../panels/contract.md) · [ADR 0004](../decisions/0004-integrate-panels-and-survey-hosts-through-one-contract.md)

---

## What changed since v0.1

Next integrates partners through one [integration contract for panels and survey hosts](../../panels/contract.md). A **panel** owns a pool of participants; a **survey host** runs the questionnaire software. Centerdata is the contract's first implementer, in both roles: the LISS panel, and its survey software Quest. v0.1 described the same mechanisms for Centerdata alone. They now live in the contract and its specification (eyra/reference `spec/`), and this briefing keeps only what is specific to Centerdata and the LISS panel.

Centerdata's proposal of December 2026 — Next calls Centerdata's API with the member's access token to list and start questionnaires — is not adopted; [ADR 0004](../decisions/0004-integrate-panels-and-survey-hosts-through-one-contract.md) gives the reasons. How Centerdata implements its side of the contract, including whether it uses that API internally, is Centerdata's choice.

## What Centerdata builds

As the LISS panel, per the [identity provider checklist](https://github.com/eyra/reference/blob/master/spec/1-overview.md#17-what-each-role-implements) and the [CSV export](../../panels/contract.md#11-csv-for-a-panel-with-its-own-sign-in):

1. **A CSV export** of LISS members for an assignment: `sub` (the member's OpenID Connect `sub`), optionally `label`. No email: LISS members sign in through Centerdata, and several may share one email.
2. **The OpenID Connect provider** — done: Next signs LISS members in through it today (see below).

As a survey host for Quest, per the [survey host checklist](https://github.com/eyra/reference/blob/master/spec/1-overview.md#17-what-each-role-implements):

3. **A launch URL** that verifies Next's launch token and opens the Quest questionnaire for the member in `sub`.
4. **A redirect back** to the token's `return_url` with a result token signed by Centerdata, and the public keys that verify it: a published key set (Centerdata may reuse its OpenID Connect provider's) or keys given to Eyra.
5. **Recommended: the result webhook.**

## Setup sequence

**Once:**

1. Centerdata registers Next as an OpenID Connect client per environment — done for the test environment.
2. Centerdata gives Eyra its launch URL, audience, result keys and issuer; Eyra registers Quest in Next as an Alliance of the Centerdata organisation, which is also its sign-in.
3. The Centerdata operator becomes a member of the Centerdata organisation in Next, which shows them the Centerdata study template.

**Per assignment:**

4. The operator creates the assignment in the Next CMS.
5. The operator adds a LISS questionnaire task for each Quest questionnaire from the Centerdata study template's library and fills in its questionnaire ID.
6. The operator imports the CSV.
7. Eyra checks and publishes the assignment.

## Centerdata specifics

| | Value |
|---|---|
| Member ID | The `sub` Centerdata's OpenID Connect provider issues for a LISS member (test accounts have negative numbers, for example `-990072`). |
| Survey software | Quest. |
| Subject in the launch token | The member ID, proven by Centerdata sign-in: Centerdata records and pays per LISS member. |
| Email | Shared within a family at times. Next finds LISS members by `sub` and stores their email as `<name>+<sub>@<domain>`, which follows the email when Centerdata changes it; if that address already belongs to another account, the sign-in is refused with a support reference (contract §2). |
| Enrollment | Centerdata provisions its members directly on an assignment, by CSV (contract §1.1). There is no Pool, no Advert and no Contributions tab: Centerdata's own study template (Flux 10566346546) must not have a Contributions tab. |
| Payment | Centerdata pays its members; Next pays them nothing. |
| Consent and screening | Centerdata doesn't use Next's consent screen for now, and doesn't screen members out: a member is in or out. A member who declined consent stays deactivated, also when a later CSV lists them. |
| Passwords | A LISS member has no password in Next, and password reset and email-code sign-in refuse them (contract §2). Not enforced yet: Flux 10567255281. |
| Who acts for Centerdata | Members of the Centerdata organisation in Next: the Centerdata study template is visible only to them. |
| Questionnaire ID | Centerdata's questionnaire selection ID: alphanumeric, starting with `sel`, at most 20 characters (for example `sel0M6v8HyyK6432AoF5`). |
| OpenID Connect provider (test) | `https://messpanel.test.centerdata.nl`, with discovery. |
| Next's redirect URI | `<Next base URL>/auth/centerdata/callback` — web and mobile alike. |
| Sign-in request | Authorization Code with PKCE, scope `email`, client authentication `client_secret_post`. Next requires `sub`, `email` and `email_verified: true`. |
| Launch URL, audience, result keys, issuer | To be provided by Centerdata. |

A LISS member who signs in through Centerdata gets the `liss` profile in Next, which shows them the LISS Home in the app.

## Open questions for Centerdata

v0.1's questions 1–3 (OpenID Connect with PKCE and discovery, a stable `sub`, a verified `email`) are answered: the sign-in works on Centerdata's test environment. Questions 5 and 6 (the launch mechanism and the completion callback) are answered by the contract.

Remaining:

1. **CSV export.** Can Centerdata export the LISS members selected for an assignment with their `sub`? Who in the Centerdata organisation operates the import in Next?
2. **Launch and result.** Can Centerdata implement the launch URL and the signed result redirect, and by when? What launch URL, audience, result keys and issuer will it use?
3. **Webhook.** Can Centerdata also send results to Next's webhook?
4. **Completion without a LISS session.** A member who starts from Next has no session on the LISS site. Centerdata's own bookkeeping (status FINISHED, the payment) must not depend on one.
5. **Testing.** Which test accounts can reach `completed` on the test environment? Today test accounts never reach FINISHED.
6. **Reasons.** Which `reason` codes will Centerdata send with a result (for example for a closed questionnaire or a member who isn't selected)?

## Diagrams

Generated from `workspace.dsl`; see [`diagrams.md`](diagrams.md).

- **Context** (`structurizr-Context.png`) — the participant, Next, Centerdata and the operators on each side.
- **Sign-in** (`structurizr-SignIn.png`) — OpenID Connect Authorization Code with PKCE, the same for web and mobile.
- **Questionnaire launch** (`structurizr-QuestionnaireLaunch.png`) — the signed launch token, the questionnaire, and the signed result by redirect and webhook.

## References

- [OAuth 2.0 — RFC 6749](https://datatracker.ietf.org/doc/html/rfc6749), [OpenID Connect Core 1.0](https://openid.net/specs/openid-connect-core-1_0.html), [OpenID Connect Discovery 1.0](https://openid.net/specs/openid-connect-discovery-1_0.html), [PKCE — RFC 7636](https://datatracker.ietf.org/doc/html/rfc7636).
- [JWT — RFC 7519](https://datatracker.ietf.org/doc/html/rfc7519), [JWS — RFC 7515](https://datatracker.ietf.org/doc/html/rfc7515), [JWK — RFC 7517](https://datatracker.ietf.org/doc/html/rfc7517).
- [OAuth 2.0 Security Best Current Practice — RFC 9700](https://datatracker.ietf.org/doc/html/rfc9700).

## Glossary

- **Next** — Eyra's research platform.
- **LISS** — the Longitudinal Internet studies for the Social Sciences panel, operated by Centerdata.
- **Panel** — a company that manages a pool of research participants; Centerdata is one, with LISS.
- **Survey host** — a party that runs questionnaire software; Centerdata is one, with Quest.
- **Quest** — Centerdata's survey software.
- **OIDC** — OpenID Connect, the identity layer on top of OAuth 2.0.
- **`sub`** — the subject identifier in an ID token: a stable, never-reassigned identifier for the user at the identity provider.
- **LTI** — Learning Tools Interoperability, an education standard for launching an external tool with a signed assertion of who the user is.
