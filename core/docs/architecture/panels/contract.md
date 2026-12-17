# Integration contract for panels and survey hosts

**Status:** Draft — for review with partners, starting with Centerdata (LISS panel and Quest)
**Author:** Eyra (Melle Lieuwes)
**Date:** 2026-12-02
**Decision:** [ADR 0004](../mobile/decisions/0004-integrate-panels-and-survey-hosts-through-one-contract.md)

---

## Summary

Outside parties bring participants and questionnaires to Next assignments, on the web and in the Next mobile app. They play one or both of two roles:

- a **panel** owns a pool of research participants (its **members**);
- a **survey host** runs the questionnaire software a member fills in.

A survey host in this contract is always also the panel of the members it serves: it identifies them by the `sub` of its own sign-in, which only it knows. Centerdata is both, with the LISS panel and its survey software Quest. In Next's code a survey host is an **Alliance** (`Systems.Alliance`): an external platform Next sends participants to and gets them back from. Survey tools that aren't a panel, such as Qualtrics, have no members of their own: they are Alliances of the plain kind, an unsigned link, outside this contract.

Next defines one contract for each role, and every partner implements the same contract. How a partner implements its side — which systems, which internal APIs — is its own business; Next only sees the interfaces below.

| # | Interface | Between Next and | Direction | Required |
|---|-----------|------------------|-----------|----------|
| 1 | [Enrollment](#1-enrollment) | the panel | Panel → Next | yes |
| 2 | [Sign-in through the panel](#2-sign-in-through-the-panel) | the panel | Next → Panel | yes |
| 3 | [Questionnaire launch](#3-questionnaire-launch) | the survey host | Next → Host | yes |
| 4 | [Questionnaire result](#4-questionnaire-result) | the survey host | Host → Next | yes |

All of it is plain HTTPS, CSV, OpenID Connect and signed JSON Web Tokens (JWT, [RFC 7519](https://datatracker.ietf.org/doc/html/rfc7519)). Nothing in it is specific to one partner.

## Why one contract

- **Small and done once.** A survey host verifies one signed token, redirects back with one signed result, and publishes its public keys: a few lines with a standard JWT library in any language. A panel exports a CSV. Neither builds an API for Next or has to version one for Next.
- **A partner's internals stay its own.** Next never calls a partner's systems, so a partner can change its software and internal APIs whenever it likes, without coordinating with Eyra.
- **No partner credentials leave the partner.** Next never receives or stores a member's access token for a partner's APIs. Each side holds only its own private key; trust is revoked by rotating a key.
- **The survey host stays in control.** It decides at every launch whether this participant may take this questionnaire, and reports `unavailable` when not.
- **Independent of sessions.** A launch works however long ago the member signed in to Next, and without a session at the survey host.
- **A familiar pattern.** It is the shape of an LTI launch in education and of the entry and exit redirects market research uses, with signatures on both legs.
- **The same terms for everyone.** One conformance test in Next checks every survey host, against Next's [reference survey host](#reference-survey-host).

## Terms

- **Panel** — a company that manages a pool of research participants, its **members**.
- **Member ID** — the panel's identifier for a member: the `sub` of the panel's own sign-in (stable, never reassigned, opaque to Next).
- **Survey host** — a panel that also runs questionnaire software and implements interfaces 3 and 4; an Alliance in Next's code.
- **Questionnaire ID** — the survey host's identifier for one of its questionnaires, opaque to Next.
- **Questionnaire task** — a task in a Next assignment's workflow that sends the participant to a questionnaire at a survey host.

## Setup

**Once per panel**, Eyra registers the panel in Next with its name and its OpenID Connect provider (Interface 2).

**Once per survey host**, Eyra registers the host as an Alliance of the panel's organisation in Next, with:

- its name;
- its **audience** — the value Next puts in `aud` of a launch token, chosen by the host (for example its base URL);
- its **launch URL** — where Next sends a participant with a launch token, one for all its questionnaires;
- its **result keys** — the public keys that verify its results: either the URL of a [JWK Set](https://datatracker.ietf.org/doc/html/rfc7517) the host publishes, or, for a host that can't publish one, the public keys themselves as JWKs, stored by Eyra. Next follows at most 3 redirects from that URL, each over https to the same host as the registered URL (host names compared in any letter case); a redirect to another host, such as `www.` or a CDN, isn't followed and the host's results are refused, so register the URL the set is finally served from. Result keys change only through the registration, by one of Eyra's system admins, like the rest of it: a key that arrives by mail or any other channel is never accepted without that;
- its **issuer** — the value the host puts in `iss` of a result;

Next keeps `audience` and `issuer` unique across Alliances, so a token names exactly one. Only Eyra's system admins register or change an Alliance.

The survey host needs, from Next, Next's **issuer** (Next's base URL, for example `https://next.eyra.co`), Next's key set at `<issuer>/.well-known/jwks.json`, and Next's result webhook URL (§4.4).

**Per assignment**, the panel's operator. An assignment belongs to the panel of the study template it was made from. Next checks every create and every import against that template's audience, only members of the panel's organisation; an import enrolls members of that panel only.

The operator:

1. creates the assignment in the Next CMS;
2. adds a questionnaire task for each questionnaire from the template's library, where its survey host is already set, and fills in its **questionnaire ID**. The Alliance comes only from the library block and the launch URL only from the Alliance's registration: the CMS doesn't let anyone change either on a task, so a launch never goes anywhere but the registered launch URL;
3. imports the panel's members (Interface 1).

Eyra checks and publishes the assignment.

## 1. Enrollment

A panel in this contract has its own sign-in (Interface 2), which a CSV's `sub` comes from; in practice that is a panel with its own survey software, such as Centerdata. It enrolls its members by CSV.

### 1.1 CSV, for a panel with its own sign-in

The operator enrolls the panel's members on an assignment by uploading a CSV in the Next CMS. Members then sign in through the panel (Interface 2). The CSV is the declarative truth for the assignment's participants: an import replaces the list, except for participants who already started (they are kept). A participant missing from a new CSV is deactivated, not deleted, and a later import that lists them again makes them active again. Nothing is deleted: results and the users an import created stay. An import itself is not recorded: Next keeps no import history or audit trail.

| Column | Required | Purpose |
|---|---|---|
| `sub` | yes | The member ID: the `sub` the panel's sign-in issues for the member. |
| `label` | no | A free-form handle for operators (a name, a batch tag). Per assignment, not per member. |

RFC 4180 CSV, UTF-8, header row, any column order. Other columns are ignored. The identifier column's name says how members are identified; `sub` is the only one today. Should Next ever enroll members by email, that is a second format, with an `email` column. Validation and the confirmation step are in [`csv-import.md`](csv-import.md).

An import may create a Next user for a member it hasn't seen; it never changes an existing user's fields. Only sign-in (Interface 2) updates them.

### 1.2 Panels without their own sign-in

Not part of this contract. Next's existing invite links (`Systems.Affiliate`) serve such panels today, outside it.

## 2. Sign-in through the panel

Required: the CSV's `sub` is the `sub` this sign-in issues (§1.1).

- [OpenID Connect](https://openid.net/specs/openid-connect-core-1_0.html) Authorization Code flow with PKCE, with discovery (`/.well-known/openid-configuration`).
- One client registration per Next environment, with Next's redirect URI.
- The ID token's `sub` **is the member ID** (the same value as in the CSV), plus `email` and `email_verified`, which must be `true`; otherwise Next refuses the sign-in.
- The `sub` contains only letters, digits, `.`, `_` and `-`, and `<name>+<sub>` together is at most 64 characters, so `<name>+<sub>@<domain>` stays a valid address; otherwise Next refuses the sign-in.
- Next finds the member by `sub`, never by email: several members may share one email, such as a family. Next stores it as `<name>+<sub>@<domain>` (`jan@example.nl` becomes `jan+12345@example.nl`): unique in Next, and at most providers still delivered to the shared inbox. When the panel's email for a member changes, their next sign-in moves the stored address along (`piet@other.nl` makes it `piet+12345@other.nl`). This includes an account from before Next derived addresses, whose email is the panel's email as it was then (`jan@example.nl`). It keeps that email until the panel's email changes, and then moves to `<name>+<sub>@<domain>` too.
- Next keeps the `sub` in one place, with the member's account, whether the CSV or a sign-in brought it; the participant's id in an assignment's data, the launch token and the result check all read it from there. Deleting the member's account, or moving it to another sign-in provider, removes it from Next.
- A user who signs in through a provider (a panel's sign-in, and likewise Google, SURFconext or Apple) has no password: password reset and email-code sign-in refuse them. That is Next's rule for every provider, not only for panels.
- If the `<name>+<sub>@<domain>` address is already held by an account other than the one Next found by this `sub`, Next refuses the sign-in and never links the two accounts: anyone can sign up with that address, since its confirmation lands in the shared inbox. The member sees a page, without being signed in, with a short reference code and how to reach support. Next reports an error to its monitoring (AppSignal) carrying that code, the provider, the `sub` and the id of the account that holds the address, but no email address.
- The same flow serves web and the mobile app: Next runs it server-side.

Next uses only the ID token. It does not keep or use the panel's access token, so the panel's own APIs are never part of this contract.

## 3. Questionnaire launch

### 3.1 Flow

1. A signed-in participant taps **Start** on a questionnaire task.
2. Next creates a **launch token** and redirects the participant's browser (`GET`) to the survey host's launch URL with the token added as the query parameter `launch_token`. Next only launches in a session that the survey host's own sign-in started (the provider sign-in of that organisation): an account that merely has that provider linked, but signed in another way, is asked to sign in there first.
3. The survey host verifies the token (§3.3), decides whether the participant may take the questionnaire, and opens it — however it likes.
4. When the participant finishes or stops, the host sends them back to the token's `return_url` with a result (§4).

The participant is already signed in to Next; the launch is not a sign-in. The survey host does not need its own session for the participant: the launch token says who they are.

### 3.2 Launch token

A JWT signed by Next with an asymmetric key (`ES256` or `RS256`). Its header carries the key's `kid` and the type `typ`: `questionnaire-launch+jwt`.

| Claim | Value |
|---|---|
| `iss` | Next's issuer. |
| `aud` | The survey host's audience. |
| `sub` | The member ID: the `sub` the survey host's own sign-in issued for this participant. |
| `questionnaire_id` | The questionnaire ID from the task. |
| `return_url` | Where the host sends the participant back to (§4.3). |
| `jti` | A unique launch ID. The host echoes it in the result. |
| `iat`, `exp` | Issued at, and expiry: `iat` + 60 seconds. |

### 3.3 What the survey host checks

1. The header: `alg` is `ES256` or `RS256` — never `none` or an `HS*` algorithm, whatever the token says — and `typ` is `questionnaire-launch+jwt`. The host ignores any `jku`, `x5u`, `jwk` or `x5c` header: it takes keys only from Next's key set.
2. The signature, against the key in Next's key set with the header's `kid`. The host fetches the key set from Next's issuer as configured at the host (`<issuer>/.well-known/jwks.json`), never from a URL built from the token's own `iss`; it caches the set and fetches it again for an unknown `kid`, at most once a minute, so tokens with made-up key IDs can't make it hammer Next. The host keeps Next's set for at most 5 minutes before fetching it again, and uses a set it fetched more than 15 minutes ago for nothing, also while fetching fails: a key Next removed from its set stops working at the host within 15 minutes (the same limits Next applies to the host's keys, §4.1).
3. `iss` is Next's issuer and `aud` is the host's own audience.
4. `exp` has not passed (allow at most 30 seconds of clock skew).
5. `jti` has not been used before (keep used IDs until `exp` plus the 30 seconds of clock skew).

These are the rules of [RFC 8725](https://datatracker.ietf.org/doc/html/rfc8725), the JWT best current practices; a JWT library configured with an allowed-algorithm list does most of them.

If any check fails, the host shows its own error page and does **not** redirect: an unverified `return_url` can't be trusted.

Once the token checks out, the host removes it from the address bar (by redirecting to its own URL without `launch_token`) and serves the questionnaire with `Referrer-Policy: no-referrer`. The token is signed, not encrypted: it shows the `sub` and the questionnaire to anyone who later reads the URL.

If the token is valid but the participant can't take the questionnaire (not selected, closed), the host redirects to `return_url` with status `unavailable`. If the participant already finished it at the host, outside Next, the status is `completed`.

## 4. Questionnaire result

### 4.1 Result token

A JWT signed by the survey host with one of its result keys, using an asymmetric algorithm (`ES256` or `RS256`); the header carries the key's `kid` and the type `typ`: `questionnaire-result+jwt`. Next does not accept shared-secret signatures (`HS256`): with those, Next would hold a key that can forge results.

| Claim | Value |
|---|---|
| `iss` | The host's issuer. |
| `aud` | Next's issuer. |
| `sub` | As in the launch token. |
| `questionnaire_id` | As in the launch token. |
| `launch` | The launch token's `jti`. |
| `status` | `completed`, `incomplete` or `unavailable` (§4.2). |
| `reason` | Optional: the host's own code for the status, such as `screenout`, `quota_full`, `closed` or `not_selected`. |
| `jti` | A unique result ID. |
| `iat`, `exp` | Issued at, and expiry: `iat` + 5 minutes. The host signs a new token, with a new `jti`, for every delivery (§4.4). |

Next checks, in this order:

1. The header, by the same rules as §3.3: `ES256` or `RS256`, `typ` `questionnaire-result+jwt`, no keys from the header.
2. The signature, against the result keys of the host whose issuer is `iss`. Next keeps a published key set for 5 minutes; a `kid` it doesn't know makes it fetch the set again, at most once a minute per host. When a fetch fails, Next keeps using the set it last fetched, but for at most 15 minutes after that fetch: a key the host removed from its set stops being accepted within 15 minutes, also while Next can't reach the set. Results that arrive while Next has no usable set are refused; the host's webhook retries (§4.4) deliver them once the set can be fetched again.
3. `aud` is Next's issuer and `exp` has not passed (30 seconds of clock skew).
4. `launch` is a launch Next issued **to this host**, for this `questionnaire_id`, and `sub` is the member it launched, as Next knows them now: once Next no longer has the member's `sub` (above, §2), it refuses every result for them, also a retry of one it already recorded. A result from another host for the same launch is rejected.
5. A result Next already has for this `launch` and `status` is acknowledged as it is, without the next check.
6. `jti` has not been used before by this host (Next keeps used IDs until `exp` plus the 30 seconds of clock skew).

### 4.2 Status

The status says what Next does with the task, not why; the host's reason goes in `reason`.

| Status | Next | For example |
|---|---|---|
| `completed` | The task is done; rewards follow. | Finished — also when finished earlier at the host, outside Next. |
| `incomplete` | The task stays open; the participant can start again. | Stopped partway. |
| `unavailable` | The task ends without completion; the participant can't start again. | Not selected, questionnaire closed, screened out, quota full. |

Next stores and reports `reason` but never acts on it. Whether a study rewards, say, screen-outs is a study setting that may read `reason`; it doesn't change the contract.

### 4.3 Return

The survey host redirects the participant to `return_url` with the result token as the query parameter `result`. Next records the result, then redirects to the assignment, so the token doesn't stay in the address bar.

### 4.4 Webhook

Recommended: the host also `POST`s a result token for every result to Next's result webhook URL, with `Content-Type: application/jwt` and the token as the body. This records the result even when the participant never comes back (closed the app, lost the connection).

- Next answers `204` once the result is recorded, also for a result it already has.
- On any other answer or no answer, the host retries with backoff for at least 24 hours, signing a new result token for every attempt: a token's 5 minutes would run out long before the retries do.

The same result arriving twice (the same `launch` and `status`), by return and by webhook, is recorded once.

### 4.5 Several results for one task

A task can get several results: from the return and the webhook, from a participant who stops and starts again, or late, from a webhook retry. Next applies them by these rules, whatever order they arrive in:

- `completed` and `unavailable` are final. The first final result ends the task; no later result reopens or changes it.
- `incomplete` changes nothing once the task has a final result, and counts only for the task's newest launch.
- A host sends at most one final result per launch; it may send `incomplete` before it.
- A reward follows the task's first `completed`, once.

Next keeps every result it accepts, for reporting.

## 5. Later extensions

Not part of the first version; added when a partner needs them.

### 5.1 Status query

A survey host may expose a status endpoint, so Next can catch up on a lost result: given a `sub` and a questionnaire ID, the latest status. Next would call it with client credentials issued by the host.

### 5.2 Launch by form `POST`

A per-host setting under which Next posts `launch_token` to the launch URL from an auto-submitting form instead of redirecting with it in the query string, keeping the token out of server logs, browser history and `Referer` headers. The token and the host's checks stay the same. Not in the first version: the token is single-use and expires in 60 seconds, so a logged token can't be replayed, and the host removes it from the URL and sends no referrer (§3.3). `GET` is the simplest for a host to build.

## Reference survey host

Next provides a reference survey host: a minimal questionnaire, with a test sign-in of its own, that implements interfaces 2 to 4 — it signs participants in, verifies the launch token, shows a few questions, and returns a signed result by redirect and webhook. It is the counterpart of Next's conformance tests, a demonstration, and a working example for makers of survey software. Its code and a table of which part of this contract each module shows are in [`next/test/support/reference_survey_host`](../../../next/test/support/reference_survey_host/README.md).

Survey tools that aren't a panel, and survey hosts that can't implement interfaces 3 and 4, are linked through Next's plain questionnaire task (a URL with Next's participant ID and a callback), without the guarantees of this contract.

## What a panel implements

1. An OpenID Connect provider whose `sub` is the member ID.
2. A CSV export of its members for an assignment: `sub`, optionally `label`.

## What a survey host implements

1. Everything a panel implements: its own sign-in, whose `sub` is what Next sends back in the launch token.
2. A launch URL that verifies Next's launch token and opens the questionnaire.
3. A redirect back to `return_url` with a result token signed with its private key, and the matching public keys: a published key set, or keys given to Eyra.
4. Recommended: the result webhook.
