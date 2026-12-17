# SDK architecture and backend compatibility

Development version: **0.3.0-dev.1**, aligned with backend **5389fc2**. This is a development SDK, not a claim of production liveness or independently verified identity.

## Ownership

| Layer | Responsibility | Does not own |
| --- | --- | --- |
| Backend | Workflow order, contracts, selected providers, normalized records, customer profiles and business review | Mobile navigation or device permissions |
| Immutable contracts/models | Validate mandatory fields; retain optional source/customer/review/attempt metadata | Provider HTTP adapters or approval decisions |
| Native transport | Scoped credentials, one-use exchange, bounded requests, upload policies and safe HTTP errors | Widget state or automatic mutation retries |
| Session controller | Revisions, terminal states, exact pending submissions, expiry and draft serialization | Camera/GPS plugins or visual style |
| Presentation | Server-owned fields/options, clear processing/review/simulation states and scoped branding | Choosing verification outcomes or inventing identity facts |
| Device adapters | Capture/files and one foreground location fix with cancellation | Verification, liveness verdicts or background tracking |

The existing `/workflow-sessions/:id` execution routes remain authoritative. `/verifications` and `/customers` management endpoints belong to the dashboard or merchant backend and must not be called using embedded owner/admin credentials.

## Camera assessment

The [camera flow](camera-challenge.md) uses the existing authenticated native transport and current session revision. CameraSequence validates the two issued actions and limits. CaptureProgress selects ordered holds from local movement hints. The native plugin processes upright JPEGs in memory. The SDK sends the batch to the server for assessment and accepts a selected asset only for a consistent, passing v2 response. The ordinary submission remains the only step advancement. Platform hints are advisory.

## Launch targets and customer continuity

`LuliVerify.launch` accepts exactly one `workflowId` or `releaseId`. Existing release-based callers remain valid. A stable workflow target adopts the latest publication for a **new** session; an existing grant/resume stays pinned to its original release, revision and expiry.

Public launches use `/mobile/launches` and a publishable key. The backend creates a profile automatically; the SDK does not add a customer-creation request. The returned customerId is exposed in session and result metadata. customerReference is untrusted correlation, not identity. Public requests never send customerId or externalCustomerId.

For repeat merchant customers, authenticate the app user on the merchant server, then create a native grant using `/merchant/mobile-workflow-sessions` with externalCustomerId/customerId and the desired target. The app passes the returned data to `LuliVerifyNativeGrant.fromJson`, then calls `LuliVerify.launchWithGrant`. Native resume uses the same SDK entry point with a new server-authorized grant. `launchHostedGrant` accepts a one-use hosted grant and a registered HTTPS return URL. No merchant secret is part of SDK configuration or requests.

## Execution and review semantics

- `testOnly` means all selected verification services are simulated. False can still represent a mixed workflow.
- Each contract's execution source and submission testOnly govern its own capture/simulation behavior. Provider source takes precedence over contradictory legacy test flags.
- Ordinary simulated checks omit a scenario override and use the backend's default or workflow-pinned outcome. There is no customer outcome picker.
- Simulated liveness remains labelled simulation; a photo is never treated as real liveness. Simulated OTP explicitly says no SMS/email is sent. Camera assessments run separately and never promote a simulated result to a live approval.
- Completion is a technical lifecycle state, not merchant approval. Optional review metadata can show submitted-for-review. The merchant must confirm authoritative results through its server or a signed webhook.
- SDK models preserve unknown optional metadata and review states without inventing a success interpretation. New mandatory contract shapes still fail explicitly.

## Paid-attempt safety

The controller keeps an uncertain submission's exact envelope and idempotency key in memory. It refreshes authoritative state and disables fresh submissions while the original attempt is outstanding. An explicit retry uses the original body/key and is available only when the same revision and backend attempt state permit it. It never starts a new paid attempt automatically.

Pending bodies are not persisted. If the app process is lost after a provider request was claimed, an unknown/cached attempt can require merchant-assisted recovery; the SDK must not guess an old input body or silently create a replacement check. Capture results, callbacks and rate-limit errors do not override this rule.

## Drafts, data lifetime and device adapters

The native screen debounces optional resume-enabled drafts and serializes them with submissions. Current session revision is used on every save; final submit waits for an in-flight save. Only contract-defined scalar fields are saved. Fields marked sensitive, OTP/code/image/token/selfie fields and evidence bytes are excluded. Private inputs remain transient and may require re-entry after process restart.

Unauthorized, forbidden and missing-session responses clear transport/controller snapshots. Terminal/expired/access-ended screens cancel draft timers/location requests and clear transient answers. Captured image buffers and one-use tickets stay within their existing owners and are disposed. No body containing provider/identity data is logged by the SDK.

Location is a foreground user action offered only when contracts contain latitude and longitude. It uses a cancellable one-fix stream, a 20-second deadline and explicit disabled/denied/permanently-denied states. No background location or persistent device identity is collected. Plugins can be replaced at the location interface for testing or advanced presenters.

## Branding

Branding is a sanitized ThemeExtension scoped to the SDK route. Supported fonts are bundled Geist, Inter, Roboto, DM Sans and Manrope; Arial uses the platform family with system fallback. Font licenses are bundled and registered. No remote font download occurs during verification.

Filled, outlined, tonal, elevated, text and gradient buttons consume style/color roles and sm/md/lg sizing. Controls retain at least a 48 logical-pixel touch target even when the visual button size is smaller. Radius presets win when present; full is a true pill rather than the compatibility number 24. Legacy numeric radius still works. Colors use contrast-safe fallbacks/adjustments, including gradients. Logos load only from credential-free HTTPS URLs and fail back to the display name.

The backend rasterizes PDF logos. Its 25 MiB logo-upload limit does not change evidence limits: capture/upload always follows each step's MIME, size, slot and count contract.

## Errors and diagnostics

HTTP errors expose existing SDK categories plus a small allowlist of backend machine codes and numeric Retry-After metadata. Raw response messages are discarded. Optional deployment diagnostics read `/version` without credentials and return null when unavailable. Unknown deployment versions do not block verification.

Hosted mode opens an external browser, not an iframe/WebView. The widget owns browser permission prompts, including the backend's camera/geolocation delegation contract. Verified return links remain advisory navigation only.

## Contract fixtures and release checks

`test/fixtures/current/manifest.json` records backend provenance for 34 backend-generated simulated/provider contract variants. The envelopes, IDs and dates are synthetic. These fixtures establish parser/UI policy coverage, not account entitlement, a provider's availability or live verification success.

Regenerate from a clean backend checkout with its frozen Node dependencies installed:

```sh
node tool/generate_backend_fixtures.cjs /absolute/path/to/backend FULL_BACKEND_COMMIT
```

The generator imports pure contract functions. It does not bootstrap Nest, load .env, open a database or call provider APIs. Preserve legacy fixtures as backward-compatibility tests. This same matrix can be consumed by React Native in its own update; this Flutter change does not incidentally modify that package.

Release checks: format/analyze/test package and example; validate native/hosted launch and grant flows, mixed execution, pending paid attempts, review, autosave, erasure, role-based evidence, branding and location; then build Android/iOS examples. Physical-device capture, location and verified return links need an explicit device acceptance run before claiming production readiness. Never use unit tests as proof of real provider liveness or approval.
