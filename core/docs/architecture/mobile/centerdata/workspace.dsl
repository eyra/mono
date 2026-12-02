workspace "Next ↔ Centerdata integration" "Centerdata as the first panel and survey host on Next's integration contract — web and the hybrid Next mobile app." {

  model {
    participant = person "LISS Participant" "Signs in via Centerdata; completes Centerdata-hosted questionnaires"
    cdOps       = person "Centerdata Operator" "Enrolls LISS panelists on Next assignments via CSV upload"
    eyraOps     = person "Eyra Operator" "Configures the Centerdata OIDC integration"

    next       = softwareSystem "Eyra Next"  "Research platform — web + hybrid mobile app, LiveView-based"
    centerdata = softwareSystem "Centerdata" "Operates the LISS panel and the survey software Quest; implements both roles of the contract (internal architecture opaque)" "External"

    eyraOps -> next       "Configures IdPs and clients"
    cdOps   -> centerdata "Operates"

    participant -> next        "Uses (web browser or mobile shell)" "HTTPS"
    next        -> participant "Renders UI, redirects"              "HTTPS"

    participant -> centerdata "Authenticates and completes questionnaires" "HTTPS"
    centerdata  -> participant "Auth UI, questionnaire UI, redirects"      "HTTPS"

    next       -> centerdata "OIDC sign-in (Authorization Code + PKCE)" "OIDC / HTTPS"
    centerdata -> next       "ID token + access token"                  "OIDC / HTTPS"

    next       -> centerdata "Questionnaire launch (launch token signed by Next)"          "HTTPS"
    centerdata -> next       "Questionnaire result (result token signed by Centerdata — redirect + webhook)" "HTTPS"

    cdOps -> next "Uploads CSV via Next CMS to enroll participants on an assignment" "HTTPS"
  }

  views {
    systemContext next "Context" "Who participates and which external party Next integrates with for the Centerdata integration." {
      include *
      autolayout lr
    }
    dynamic * "SignIn" "Interface 2 of the contract — a LISS participant signs in via OIDC. Identical for web and mobile." {
      participant -> next        "Clicks 'Sign in with LISS'"
      next        -> participant "302 Redirect to Centerdata /authorize (code + PKCE)"
      participant -> centerdata  "Follows redirect; authenticates"
      centerdata  -> participant "302 Redirect to /auth/centerdata/callback with code"
      participant -> next        "GET /auth/centerdata/callback?code=..."
      next        -> centerdata  "POST /token (code + PKCE verifier)" "OIDC / HTTPS"
      centerdata  -> next        "id_token + access_token" "OIDC / HTTPS"
      next        -> participant "Session established; redirect to LiveView"
      autolayout tb
    }
    dynamic * "QuestionnaireLaunch" "Interfaces 3 and 4 of the contract — a signed-in participant starts a Quest questionnaire." {
      participant -> next        "Taps 'Start' on a questionnaire task"
      next        -> participant "302 Redirect to the launch URL with launch_token (signed by Next)"
      participant -> centerdata  "Follows redirect; Centerdata verifies the token against Next's JWKS; participant completes the questionnaire"
      centerdata  -> participant "302 Redirect to return_url with result (signed by Centerdata)"
      participant -> next        "GET return_url?result=...; Next verifies against Centerdata's result keys" "HTTPS"
      centerdata  -> next        "Webhook: POST result token (signed by Centerdata)" "HTTPS"
      autolayout tb
    }
    styles {
      element "Person" {
        background "#FF5E5E"
        color "#FFFFFF"
        shape Person
      }
      element "Software System" {
        background "#4272EF"
        color "#FFFFFF"
      }
      element "External" {
        background "#FFCF60"
        color "#222222"
      }
    }
  }
}
