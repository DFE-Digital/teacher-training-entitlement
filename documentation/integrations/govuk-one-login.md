# GOV.UK One Login Integration

## 1. Introduction

The Teacher Training Entitlement (TTE) service uses **GOV.UK One Login** at the
identity verification level for participant authentication. One Login is not
called directly — TTE talks to **Teacher Auth**, DfE's OIDC proxy service, which
in turn proxies authentication to One Login. The same integration also provides
TRN lookup and activation via the **Teacher Record Service (TRS) API**.

This document is the deep dive on the OIDC protocol, token lifecycle, TRN
activation, and sign-out. For the registration-journey view of authentication
(user provisioning, session expiry, the sign-in button in the wizard) see
[`registration/authentication.md`](../registration/authentication.md).

For a listing of all external integrations see
[`integrations/README.md`](./README.md).

## 2. Architecture overview

```mermaid
flowchart LR
    P[Participant] -->|HTTPS| TTE[TTE Service]
    TTE -->|OIDC Auth Code + PKCE| TA[TeacherAuth]
    TA -->|Auth Request| OL[GOV.UK One Login]
    TA -->|Token Exchange| TTE
    TTE -->|PUT /v3/trn-request/activate| TRS[TRS API]
    TRS -->|POST /webhooks/trs/messages<br/>trn_request.completed| TTE
```

## 3. OIDC configuration

- **OmniAuth strategy**: `Omniauth::Strategies::TeacherAuth` at
  `lib/omniauth/strategies/teacher_auth.rb`. It extends
  `OmniAuth::Strategies::OpenIDConnect`.
- **Discovery**: enabled — the strategy fetches the provider's
  `/.well-known/openid-configuration` to locate endpoints automatically.
- **PKCE**: enabled (`option :pkce, true`).
- **Scopes**: `email openid profile teaching_record offline_access`.
  - `offline_access` is critical: it causes Teacher Auth to return a
    `refresh_token` for users who do **not** have a TRN, allowing the service
    to re-authenticate later when activating a TRN via TRS.
- **Devise integration**: `devise_for :teachers, controllers: { omniauth_callbacks: "omniauth" }`
  (in `config/routes.rb`).
- **Callback route**: `GET /users/auth/teacher_auth/callback`.
- **Config initializer**: `config/initializers/teacher_auth.rb` reads env vars
  into `Rails.configuration.x`.
- **Devise initializer**: `config/initializers/devise.rb` configures the OmniAuth
  strategy with `client_options` (host, identifier, redirect_uri, secret),
  `issuer`, `post_logout_redirect_uri`, and `strategy_class`.

## 4. Environment variables

| Variable                     | Purpose                                                                     |
|------------------------------|-----------------------------------------------------------------------------|
| `TEACHER_AUTH_DOMAIN`        | OIDC issuer URL used as the base for discovery and all OIDC endpoints       |
| `TEACHER_AUTH_CLIENT_ID`     | OAuth2 client ID issued by Teacher Auth                                     |
| `TEACHER_AUTH_CLIENT_SECRET` | OAuth2 client secret                                                        |
| `ONE_LOGIN_HOME_URL`         | GOV.UK One Login landing page shown to users in UI links                    |
| `TRS_API_URL`                | Base URL for the TRS API (used by `TeacherAuth::ActivateTrn`)               |
| `HOSTING_DOMAIN`             | Service URL, used to build callback `redirect_uri` and post-logout redirect |

In the test environment the Teacher Auth initializer is skipped; equivalent
values are hardcoded in `config/environments/test.rb`.

## 5. Sign-in flow

1. Participant clicks **Sign in** in the registration wizard.
2. TTE redirects the user to Teacher Auth's OIDC authorization endpoint (Auth
   Code + PKCE flow).
3. Teacher Auth proxies the request to GOV.UK One Login.
4. User authenticates at One Login at the identity verification level (proves
   who they are).
5. One Login returns an authorization code to Teacher Auth, which exchanges it
   for tokens and forwards the code back to TTE's callback.
6. `OmniauthController#teacher_auth` receives the callback, extracts the
   `omniauth.auth` hash from `request.env`, stores the `id_token` in the
   session (for later OIDC logout), and calls `Teachers::FindOrCreateFromTeacherAuth`.
7. User provisioning runs (see §6). The user is signed in via Devise
   (`sign_in_and_redirect`).
8. After sign-in, the user is redirected to:
   - `/applications` if they have existing applications, or
   - the next step in the registration wizard.

## 6. User provisioning

`Teachers::FindOrCreateFromTeacherAuth` (`app/services/teachers/find_or_create_from_teacher_auth.rb`)
runs on every sign-in and matches or creates a `Teacher` record:

| Step | Match key           | What happens                                                                                                                                                            |
|------|---------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 1    | `Teacher#trn`          | Strongest identity signal. If a non-archived user with this TRN exists, merge/archive clashing email records and update `one_login_id`, `email`, `full_name`, provider. |
| 2    | `Teacher#one_login_id` | Returning user. Match by `one_login_id` and provider name, update profile fields.                                                                                       |
| 3    | (fallback)          | No match — create a new `Teacher` with the One Login ID, email, full name, TRN (if present), and date of birth.                                                            |

**On match**: any existing user with a clashing email is either merged (if the
clashing user has no TRN) or archived (email blurred, `archived_at` set).

**If TRN is present** in the Teacher Auth response: any open `TrnRequest` is
completed and its `refresh_token` is cleared — it is no longer needed. If TRN
is absent: a `TrnRequest` is opened (or its `refresh_token` refreshed) for
later use (§7, §8).

## 7. Token refresh (teachers without TRN)

Teachers who sign in without a TRN receive a `refresh_token`, stored on a
`TrnRequest` belonging to the teacher. The service keeps this token alive so it
can later call TRS on their behalf.

- **`TeacherAuth::RefreshToken`** (`app/services/teacher_auth/refresh_token.rb`):
  POSTs to `{TEACHER_AUTH_DOMAIN}/oauth2/token` with `grant_type=refresh_token`.
  Returns `{ access_token:, refresh_token: }` on success, `:invalid_token` if
  the grant has expired/been revoked, or `nil` on other errors.
- **`RefreshTeacherTokenJob`** (`app/jobs/refresh_teacher_token_job.rb`): calls
  `RefreshToken` for a `TrnRequest`. On `:invalid_token` it calls
  `TrnRequest#clear_auth_tokens!` (nulls `refresh_token` and
  `refresh_token_updated_at`).
- **`Crons::EnqueueTokenRefreshesJob`** (`app/jobs/crons/enqueue_token_refreshes_job.rb`):
  runs **hourly** (`0 * * * *`). Enqueues `RefreshTeacherTokenJob` for every
  request matching `TrnRequest.requiring_token_refresh`:
  `completed_at IS NULL AND refresh_token IS NOT NULL AND refresh_token_updated_at < 1 day ago AND activation_requested_at IS NULL`.
- **Storage**: `refresh_token` is encrypted at rest via Active Record encryption
  (`encrypts :refresh_token` in the `TrnRequest` model).

## 8. TRN activation

When a Lead Provider accepts an application for a teacher without a TRN, the
service activates a TRN via TRS.

- **`TeacherAuth::ActivateTrn`** (`app/services/teacher_auth/activate_trn.rb`):
  `PUT /v3/trn-request/activate` on `{TRS_API_URL}` with headers:
  - `Authorization: Bearer <access_token>`
  - `X-Api-Version: 20260416`
  - `Content-Type: application/json`

  Returns `{ trn: }` on success or `nil` on failure.

- **`RequestTrnJob`** (`app/jobs/request_trn_job.rb`): the orchestrator.
  1. Calls `TeacherAuth::RefreshToken` to get a fresh `access_token`.
  2. Calls `TeacherAuth::ActivateTrn` with it.
  3. If TRN returned: resolves it via `Teachers::ResolveTrn`
      - storing it on `Teacher`, completing the `TrnRequest` (clearing its `refresh_token`), or merging into an existing active teacher holding that TRN when there is no course + cohort clash.
      - On a clash (or if multiple active teachers already hold the TRN), clears `refresh_token` to stop daily polling and reports to Sentry.
  4. If TRN not returned (TRS may activate asynchronously): updates
     `refresh_token` (rotated), sets `activation_requested_at`.
  5. On `RefreshTokenError`: retries up to 5× with polynomial backoff.

- **TRS `trn_request.completed` webhook**: when TRS completes an asynchronous
  TRN request it pushes the TRN to `POST /webhooks/trs/messages`.
  1. `Trs::WebhookSignature` verifies the [HTTP Message Signature](https://www.rfc-editor.org/rfc/rfc9421.html)
     against the keys TRS publishes at `{TRS_API_URL}/webhook-jwks`
     (fetched by `Trs::WebhookSigningKeys`, cached for an hour). It also
     requires the signature to cover the `content-digest` header and checks
     that digest against the body, and rejects signatures over 5 minutes old.
     Unverified requests return `401`.
  2. The message is stored as a `TrsWebhookMessage`, keyed on the CloudEvent
     `ce-id`, so TRS redeliveries are acknowledged but not processed twice.
  3. `ProcessTrsWebhookMessageJob` dispatches by `ce-type`.
     - `Trs::TrnRequestCompletedProcessor` finds and locks the `TrnRequest` by
     `trnRequest.oneLoginUserSubject` (`TrnRequest#one_login_subject`), and
     delegates to `Teachers::ResolveTrn`
     to record `trnRequest.trn` and complete the request (or merge the waiting
     teacher into an existing active teacher holding that TRN when there is no
     course + cohort clash.)
     - If sign-in or `RequestTrnJob` has already completed
     or merged the request (including when the `TrnRequest` was destroyed by a
     merge and an active teacher already holds the TRN), the message is marked
     `processed` as a no-op.
     - `ping` messages are marked processed.
     - Other types are marked ignored.
  4. Failures (no matching `TrnRequest` and no active teacher holding the TRN,
     no TRN in the message, an archived teacher, a teacher with a different
     TRN, a course + cohort clash, or multiple active teachers already holding
     the TRN) are marked `failed` with a `status_comment` and reported to
     Sentry, leaving existing records unchanged.

  The endpoint must be registered with TRS at API version **20260515 or
  later**, the first version whose payload includes `oneLoginUserSubject`.
  See the [TRS webhook docs](https://github.com/DFE-Digital/teaching-record-system/blob/main/docs/api-designs/webhooks.md).

- **`Crons::EnqueueTrnActivationChecksJob`** (`app/jobs/crons/enqueue_trn_activation_checks_job.rb`):
  runs **daily at 06:00** (`0 6 * * *`). Re-polls TRS for pending requests that
  have `activation_requested_at` set and a `refresh_token`
  (`TrnRequest.needing_activation_check`).
  This is a fallback for webhooks that don't arrive: TRS stops retrying a
  failed delivery after about 3.5 days.

## 9. Sign-out flow

`SessionsController#destroy` (`app/controllers/sessions_controller.rb`) handles
`DELETE /sign-out`:

1. Reads `id_token` from session (stored on sign-in).
2. Calls `sign_out_all_scopes` to clear the local Devise session.
3. Redirects to `{TEACHER_AUTH_DOMAIN}/oauth2/logout` with query parameters:
   - `id_token_hint=...` (the stored `id_token`)
   - `post_logout_redirect_uri={HOSTING_DOMAIN}/sign-out`

Admin users are redirected to `/admin` instead (they have their own wizard and
do not participate in OIDC logout).

## 10. Key files

| File                                                     | Purpose                                               |
|----------------------------------------------------------|-------------------------------------------------------|
| `lib/omniauth/strategies/teacher_auth.rb`                | OIDC strategy class (extends `OpenIDConnect`)         |
| `app/controllers/omniauth_controller.rb`                 | OIDC callback handler                                 |
| `app/models/trn_request.rb`                                | Pending/completed TRN request and encrypted token     |
| `app/services/teachers/find_or_create_from_teacher_auth.rb` | Teacher provisioning on sign-in                       |
| `app/services/teacher_auth/refresh_token.rb`             | OIDC token refresh via `POST /oauth2/token`           |
| `app/services/teacher_auth/activate_trn.rb`              | TRS TRN activation via `PUT /v3/trn-request/activate` |
| `app/jobs/request_trn_job.rb`                            | TRN activation job (refresh → activate → persist)     |
| `app/jobs/refresh_teacher_token_job.rb`                  | Single-request token refresh job                      |
| `app/jobs/crons/enqueue_token_refreshes_job.rb`          | Hourly cron to queue token refreshes                  |
| `app/jobs/crons/enqueue_trn_activation_checks_job.rb`    | Daily 06:00 cron to re-poll TRS                       |
| `app/controllers/webhooks/trs/messages_controller.rb`    | Receives TRS webhook messages                         |
| `app/services/trs/webhook_signature.rb`                  | Verifies TRS webhook HTTP Message Signatures          |
| `app/services/trs/webhook_signing_keys.rb`               | Fetches and caches TRS webhook signing keys (JWKS)    |
| `app/jobs/process_trs_webhook_message_job.rb`            | Dispatches stored TRS webhook messages by type        |
| `app/services/teachers/resolve_trn.rb`                   | Resolves a TRN onto a teacher or merges duplicate teachers |
| `app/services/trs/trn_request_completed_processor.rb`    | Applies a `trn_request.completed` TRN via `ResolveTrn` |
| `app/controllers/sessions_controller.rb`                 | Sign-out with OIDC `id_token_hint` logout             |
| `config/initializers/teacher_auth.rb`                    | Reads env vars into `Rails.configuration.x`           |
| `config/initializers/devise.rb`                          | OmniAuth strategy configuration                       |

## 11. Testing

- The Teacher Auth initializer (`config/initializers/teacher_auth.rb`) is
  skipped in test via `unless Rails.env.test?`. Test-specific values are
  hardcoded in `config/environments/test.rb`.
- Devise's `secret_key` is hardcoded in `config/initializers/devise.rb` for
  the test environment.
- **OmniAuth test mode** is enabled in specs via
  `OmniAuth.config.test_mode = true`. Mock responses are registered with
  `OmniAuth.config.add_mock(:teacher_auth, ...)`.
- **Shared context**: `spec/support/shared_contexts/stub_teacher_auth.rb`
  provides a `Stub Teacher Auth Responses` context with configurable fields
  (`teacher_trn`, `teacher_uid`, `teacher_email`, etc.) and sets up the mock in a
  `before` block.
- **Factory**: `spec/factories/teachers.rb` defines a `:with_one_login_id` trait
  that sets `one_login_id` and `provider` for FactoryBot Teacher records used in
  integration tests.

## 12. Related docs

- [`registration/authentication.md`](../registration/authentication.md) —
  registration-journey view (user provisioning, session expiry, TRN acquisition
  from the participant's perspective).
- [`integrations/README.md`](./README.md) — full integration index.

