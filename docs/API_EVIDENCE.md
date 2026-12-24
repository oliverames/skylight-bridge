# Skylight API Evidence and Compatibility

Evidence was refreshed on July 15, 2026, except for the authorization contract, which was re-verified on September 11, 2026 against web bundle `index-f9dfe465ae73809e4186af133113b8bb.js`, and two-step verification, which was checked on December 24, 2026. Skylight still does not publish a supported public Calendar API.

## Source priority

1. [Live Skylight web bundle](https://ourskylight.com/_expo/static/js/web/index-db6c51f7d0e1cdbc5e6e08a465068e7d.js)
2. [go-skylight v0.1.8](https://github.com/sebrandon1/go-skylight/releases/tag/v0.1.8)
3. [Successful July 13, 2026 integration run](https://github.com/sebrandon1/go-skylight/actions/runs/29233209721/job/86761849295)
4. [go-skylight integration tests](https://github.com/sebrandon1/go-skylight/blob/main/lib/integration_test.go)
5. [HAR-derived OpenAPI project](https://github.com/TheEagleByte/skylight-api)
6. [OpenClaw skill mirror](https://playbooks.com/skills/openclaw/skills/skylight-skill)

The live web bundle is newer than OpenClaw and parts of the current community clients. OpenClaw is historical evidence, not the implementation authority.

## Current transport

```text
API root: https://app.ourskylight.com/api
API version header: Skylight-Api-Version: 2026-05-01
Authorization: Bearer <access token>
OAuth client: skylight-mobile
OAuth scope: everything
```

Current login uses a web session, a PKCE-protected OAuth authorization code exchange, an access token, and a rotating refresh token. The old OpenClaw Basic-auth session endpoint is stale.

## Important corrections

- Current list kinds are `to_do`, `shopping`, and `other`.
- The current list visibility field is `hide_on_device`.
- Current Task Box routes use `/frames/{frameId}/task_box/items`.
- The live app models routines as chores carrying a `routine` field.
- `/frames/{frameId}/chores/all` returns grouped `chores` and `routines` buckets rather than a top-level `data` collection; each occurrence carries its series ID in `attributes.series`.
- Recurring chore writes require exactly one `BYHOUR` value (`6`, `14`, or `20`), occurrence completion requires `instance_date` and `instance_time` with a blank `category_id`, and recurring deletion requires `apply_to=all`. These contracts were exercised against the live account on July 15, 2026.
- Standalone `/routines` routes are experimental and absent from the live bundle.
- The current API header version is `2026-05-01`.
- `/oauth/authorize` requires PKCE. A request without `code_challenge` returns HTTP 400 instead of the 302 carrying the code, which broke app sign-in until 1.7.3. Send `code_challenge` with `code_challenge_method=S256` on authorize and the matching `code_verifier` at token exchange. Verified on September 11, 2026 against web bundle `index-f9dfe465ae73809e4186af133113b8bb.js`, which builds the `skylight-mobile` request with expo-auth-session, whose `usePKCE` defaults to true (`usePKCE=e.usePKCE??!0`) and which Skylight never disables. Unauthenticated probes of `/oauth/authorize` do not test this: they return 302 to `/auth/session/new` with or without a challenge, because they stop short of the authenticated step.

## Two-step verification

Checked on December 24, 2026 using only pages that need no sign-in: `GET /auth/session/new`, web bundle `index-87f0b5e3aa547c254ee3ec670479a768.js` with its `welcome` and `two-step-verification` chunks, and Skylight's [help article](https://skylight.zendesk.com/hc/en-us/articles/56356817050651-Two-step-Verification), last updated November 9, 2026. No sign-in was attempted.

What those sources show (Grade B):

- After the password, Skylight emails a 6-digit code. It lasts 10 minutes, a new code cancels the last one, and resends are limited.
- New accounts have two-step verification on. Turning it on signs the account out of Skylight's mobile and web apps.
- The app's settings call it `email_mfa_enabled` and use `mfa_enrollment` routes. Those turn the feature on or off. They do not answer a sign-in challenge.
- Skylight's own client signs in by opening `/oauth/authorize` in a private browser session. No code form for sign-in was found in the client. It sends a `state` value and refuses a redirect that does not return the same one, so the server is expected to return it.
- The sign-in page has only email, password and CSRF fields. It offers no passkey or third-party sign-in.

What is not known: the URL, form fields and status codes of the challenge, its lockout pages, and how long a session lasts. `SkylightOAuthAuthenticator.isVerificationChallenge` therefore matches the names above as a guess, and an unexplained return to the sign-in page is reported as unfinished rather than as a wrong password. One user in issue #30 could sign in after turning two-step verification off. That does not show why the original reporter could not.

The app opens Skylight's page in a `WKWebView` instead of asking for the code itself, because a native form would have to guess the fields above. `ASWebAuthenticationSession` can only return an HTTPS callback for an associated domain, and the callback is on `ourskylight.com`. Passkeys would need more work if Skylight adds them, because a web view cannot use them for a domain the app is not associated with.

## Confidence grades

- Grade A: present in current source and exercised by authenticated integration tests
- Grade B: present in the live Skylight bundle but not independently exercised
- Grade C: present only in a current community client
- Grade D: historical or contradicted evidence

The in-app API Coverage page is generated from `SkylightEndpointCatalog`. It currently records 201 unique method and path combinations across frames, devices, albums, photos, lists, chores, Task Box, rewards, recipes, meals, categories, calendars, Sidekick, notifications, account operations, and experimental routes.

## Photo behavior

Album CRUD, album membership, photo listing, photo upload presigning, and managed deletion are present in the live client. The two-step upload uses `POST /upload_url`, followed by a raw upload to a presigned object-storage URL. Album membership uses `POST /frames/{frameId}/albums/add_to` and `/remove_from`.

Official Skylight support confirms JPEG, HEIC, and PNG support, album creation and management, and the distinction between removing an album membership and deleting a photo:

- [Supported file types](https://skylight.zendesk.com/hc/en-us/articles/360024406912-What-file-types-does-Skylight-support)
- [Photos feature](https://skylight.zendesk.com/hc/en-us/articles/45778462751899-Photos)
- [Photo management](https://skylight.zendesk.com/hc/en-us/articles/45794667935003-Managing-Your-Photos)
- [Photo sizing guidance](https://skylight.zendesk.com/hc/en-us/articles/360022886012-What-is-the-recommended-size-of-photos-that-work-best-with-the-frame)

## Compatibility policy

- Decode unknown response fields without failing.
- Keep the API version configurable.
- Keep flat JSON and JSON:API envelopes separate.
- Add strongly typed operations only when request and response shapes are observed.
- Retain a generic authenticated request path for lower-priority live namespaces with incomplete schemas.
- Query `/plus_access` for Skylight Plus entitlement. Endpoint visibility does not show it.
