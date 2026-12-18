# Panels and survey hosts in Next

**Status:** Draft — for review with partners, starting with Centerdata (LISS panel and Quest)
**Author:** Eyra (Melle Lieuwes)
**Date:** 2026-12-02, external rules moved out 2026-12-11
**Decision:** [ADR 0004](../mobile/decisions/0004-integrate-panels-and-survey-hosts-through-one-contract.md)
**Specification:** [eyra/reference `spec/`](https://github.com/eyra/reference/tree/master/spec)

---

## Where the rules are

What an identity provider and a survey host do, and what Next checks of them, is the **specification** in [eyra/reference `spec/`](https://github.com/eyra/reference/tree/master/spec): sign-in and its `sub`, the launch token and the host's checks, keys and key sets, the result token, statuses, return and webhook. A change to those rules lands there first, with its conformance tests, and Next follows. "Spec §3.3" below means that section of the specification.

This document keeps Next's own side: enrollment by CSV, how Next registers partners and stores their members, and what Next does with a launch and a result. Sections 2 to 4 have the specification's numbers, so "contract §3.3" in Next's code means spec §3.3. Section 1, enrollment, is Next's own and has no counterpart in the specification, whose §1 is its overview.

| § | Interface | Between Next and | Direction | Rules |
|---|-----------|------------------|-----------|-------|
| 1 | [Enrollment](#1-enrollment) | the panel | Panel → Next | here |
| 2 | [Sign-in through the panel](#2-sign-in-through-the-panel) | the panel | Next → Panel | spec §2, Next's side here |
| 3 | [Questionnaire launch](#3-questionnaire-launch) | the survey host | Next → Host | spec §3, Next's side here |
| 4 | [Questionnaire result](#4-questionnaire-result) | the survey host | Host → Next | spec §4, Next's side here |

## Summary

Outside parties bring participants and questionnaires to Next assignments, on the web and in the Next mobile app. A **panel** owns a pool of research participants (its **members**) and signs them in; a **survey host** runs the questionnaire software a member fills in, and is always also the panel of the members it serves (spec §1.1). Centerdata is both, with the LISS panel and its survey software Quest.

In Next's code a survey host is an **Alliance** (`Systems.Alliance`): an external platform Next sends participants to and gets them back from. Survey tools that aren't a panel, such as Qualtrics, have no members of their own: they are Alliances of the plain kind, an unsigned link, outside the specification.

## Setup

What Eyra registers, and what a host gets from Eyra, is in spec §1.3. In Next:

- A panel's sign-in is a provider in Next's code and configuration (today only `Systems.Account.Auth.Centerdata`), with its name and its OpenID Connect provider.
- A survey host is an Alliance of the panel's organisation. Only Eyra's system admins register or change an Alliance, including its result keys: a key that arrives by mail or any other channel is never accepted without that.
- Next keeps `audience` and `issuer` unique across Alliances, so a token names exactly one.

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

A panel provides, besides its sign-in, a CSV export of its members for an assignment: `sub`, optionally `label`.

### 1.2 Panels without their own sign-in

Not part of this contract. Next's existing invite links (`Systems.Affiliate`) serve such panels today, outside it.

## 2. Sign-in through the panel

The protocol, the ID token and the rules for `sub` are spec §2. Next's side:

- Next finds the member by `sub`, never by email: several members may share one email, such as a family. Next stores it as `<name>+<sub>@<domain>` (`jan@example.nl` becomes `jan+12345@example.nl`): unique in Next, and at most providers still delivered to the shared inbox. When the panel's email for a member changes, their next sign-in moves the stored address along (`piet@other.nl` makes it `piet+12345@other.nl`). This includes an account from before Next derived addresses, whose email is the panel's email as it was then (`jan@example.nl`). It keeps that email until the panel's email changes, and then moves to `<name>+<sub>@<domain>` too.
- Next keeps the `sub` in one place, with the member's account, whether the CSV or a sign-in brought it; the participant's id in an assignment's data, the launch token and the result check all read it from there. Deleting the member's account, or moving it to another sign-in provider, removes it from Next.
- A user who signs in through a provider (a panel's sign-in, and likewise Google, SURFconext or Apple) has no password: password reset and email-code sign-in refuse them. That is Next's rule for every provider, not only for panels.
- If the `<name>+<sub>@<domain>` address is already held by an account other than the one Next found by this `sub`, Next refuses the sign-in and never links the two accounts: anyone can sign up with that address, since its confirmation lands in the shared inbox. The member sees a page, without being signed in, with a short reference code and how to reach support. Next reports an error to its monitoring (AppSignal) carrying that code, the provider, the `sub` and the id of the account that holds the address, but no email address.
- Next runs the sign-in server-side, for web and the mobile app alike (spec §2.1), and doesn't keep the panel's access token (spec §2.3).

## 3. Questionnaire launch

The flow, the launch token (§3.2) and what the survey host checks (§3.3) are spec §3. Next's side:

- Next only launches in a session that the survey host's own sign-in started (the provider sign-in of that organisation): an account that merely has that provider linked, but signed in another way, is asked to sign in there first.
- Next signs the launch token with its signing key (`SIGNING_KEY`) and publishes its key set at `<issuer>/.well-known/jwks.json`; after a rotation, `SIGNING_KEY_PREVIOUS` keeps the old key published until the next deploy.

## 4. Questionnaire result

The result token, what Next checks of it (§4.1), the statuses (§4.2), return (§4.3), webhook (§4.4) and how several results for one task combine (§4.5) are spec §4. Next's side:

- Whether a study rewards, say, screen-outs is a study setting that may read `reason` (spec §4.2); it doesn't change the contract.
- Next keeps every result it accepts, for reporting.
- An `unavailable` result counts the task as finished: the member carries on with the assignment's other tasks and finishes it as usual. Next reports each task an `unavailable` result ends to its monitoring (AppSignal) as an error, "Survey host reported unavailable", with the Alliance's, the assignment's and the crew task's ids, never the member's `sub`.
- Next checks the result's `sub` against the member's `sub` as it knows it now (§2): once Next no longer has it, it refuses every result for that member, also a retry of one it already recorded (spec §4.1).

## 5. Later extensions

In spec §5: a status query and launch by form `POST`.

## Reference implementations and conformance

[eyra/reference](https://github.com/eyra/reference) holds the specification, its conformance tests and reference backends, an identity provider and a survey host, for Next's dev and staging environments and as an example for makers of survey software. Next's own end-to-end test runs against the reference survey host in its test support, [`next/test/support/reference_survey_host`](../../../next/test/support/reference_survey_host/README.md).

Survey tools that aren't a panel, and survey hosts that can't implement interfaces 3 and 4, are linked through Next's plain questionnaire task (a URL with Next's participant ID and a callback), without the guarantees of this contract.
