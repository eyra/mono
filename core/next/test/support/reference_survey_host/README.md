# Reference survey host

A minimal survey host on the other side of Next's [panel contract](../../../../docs/architecture/panels/contract.md). It is three things at once:

- **Next's conformance test.** Next's tests run the whole contract against it, in a browser: sign in, launch, questionnaire, return and webhook.
- **A demonstration** of what a survey host does.
- **A working example for makers of survey software.** Each part of the contract is one short module that uses only Erlang's `:public_key`, a JSON library and an HTTP client, so each step is visible; in another language a JWT library does most of it.

It lives in Next's test support, so it never ships with Next.

## What it shows

| Contract | What the host does | Module |
|---|---|---|
| 2. Sign-in through the panel | An OpenID Connect provider: discovery, the Authorization Code flow with PKCE (`S256`), one client (Next, authenticated by `client_secret_post` or `client_secret_basic`, the secret compared in constant time; a malformed `Authorization` header gets a 401), ID tokens signed `RS256` with `sub`, `email` and `email_verified: true`. Instead of a password, the member types the `sub` and email to sign in with. | `sign_in.ex` |
| 3.3 What the survey host checks | Every check, in the contract's order: the header (`ES256` or `RS256`, `typ` `questionnaire-launch+jwt`, no keys from the header), the signature against Next's key set fetched from the configured issuer (again for an unknown `kid` or a set older than 5 minutes, at most once a minute: the first launch claims the fetch atomically and any other launch waits for it, so concurrent launches fetch once; a set last fetched more than 15 minutes ago is used for nothing, also while fetching fails, the limits Next applies to a host's keys), `iss` and `aud`, `exp` with 30 seconds of clock skew, `jti` used once. A failed check shows an error page and never redirects. | `launch.ex`, `jwt.ex` |
| 3.3 After the checks | Takes the token out of the address bar by redirecting to its own URL, and serves the questionnaire with `Referrer-Policy: no-referrer`. That URL alone doesn't open the questionnaire: the redirect gives the launching browser a secret in an HttpOnly, `SameSite=Lax` cookie for that URL, and showing, submitting, stopping or screening out without it is refused (403). Decides at every launch whether the member may take the questionnaire: a closed one goes straight back as `unavailable` (`reason` `closed`), one the member already finished as `completed`. | `questionnaire.ex` |
| 4.1, 4.2 Result token | `iss`, `aud`, `sub`, `questionnaire_id`, `launch`, `status`, an optional `reason`, a new `jti`, 5 minutes to live; signed `RS256` with `typ` `questionnaire-result+jwt`. Submit gives `completed`, Stop for now `incomplete`, Screen me out `unavailable` with `reason` `screenout`. | `result.ex`, `questionnaire.ex` |
| 4.3 Return | Redirects to `return_url` with the result token as `result`. | `result.ex` |
| 4.4 Webhook | Posts a result token to Next's webhook (`Content-Type: application/jwt`) before the return, and retries with backoff (1 second, doubling up to an hour), each time with a new token, for 24 hours while Next doesn't answer `204`; it stops at the first `204`. | `result.ex` |
| Setup | Publishes its public key at `/.well-known/jwks.json`, for its ID tokens and its results. | `reference_survey_host.ex` |

## What it leaves out

It is an example, not a product:

- It keeps everything in memory (codes, launches, used token IDs, who finished what) and forgets it on a restart. A real host keeps used launch IDs at least until they expire, also across restarts.
- Its sign-in has no passwords and believes any `sub` and email typed into it.
- It has one key, made at start, and no key rotation.
- It allows `http://` URLs, as Next's tests do; a real host and Next use HTTPS only.
- Its questionnaire is two questions whose answers go nowhere.

## Running it

The tests start it on a free port, next to Next's test server:

```sh
cd core
# The contract end to end in a browser (needs chromedriver, see NextWeb.FeatureCase)
BUNDLE=next mix test next/test/features/reference_survey_host_test.exs --only feature
# The host's own checks
BUNDLE=next mix test next/test/reference_survey_host
```

`Next.ReferenceSurveyHost.start/1` takes Next's issuer, Next's client registration and, optionally, a port, the closed questionnaires and how long to retry the webhook (`reference_survey_host.ex` lists the options). On the Next side, it is registered as an Alliance whose launch URL is `<host>/launch`, whose audience and issuer are the host's URL and whose result keys are at `<host>/.well-known/jwks.json`.

Next has no generic panel sign-in yet: the end-to-end test points Next's Centerdata sign-in at the host (`config :mica, Systems.Account.Auth.Centerdata, base_url: <host>`). The Alliance's identity provider is then `centerdata`.
