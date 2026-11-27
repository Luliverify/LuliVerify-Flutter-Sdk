# Flutter/backend parity validation — 2026-11-27

Package: `luliverify_flutter` **0.2.0-dev.1** (published development release).
Baseline SDK commit: `10e1485`. Backend source contract: `7d07651`.

## Delivered

- Backward-compatible release launches plus stable workflow targets.
- Managed native/hosted merchant grants and native authorized resume.
- Optional customer, execution-source, simulation, outcome and review metadata.
- Per-check simulation policy without a customer-selected outcome. Simulation and
  pending review are explicit; a photo is not presented as proof of liveness.
- Immutable exact-envelope recovery for uncertain submissions; no automatic paid
  retry or new request while an attempt remains outstanding.
- Optional serialized scalar drafts, access-revocation cleanup and safe HTTP
  categories/machine codes/Retry-After. Existing custom transports remain valid.
- Scoped branding, bundled licensed fonts, logo fallback, all backend button styles,
  sizes and radius presets, contrast fallbacks and minimum 48-pixel touch targets.
- Cancellable foreground GPS adapter and Android/iOS host setup instructions.
- Optional unauthenticated deployment diagnostics; existing execution routes retained.
- README, integration/architecture guides, changelog and public/server-grant examples.

## Checks performed

Environment: Flutter 3.47.0, Dart 3.13.0, macOS/Xcode 27.2 and Android SDK 36.1.

| Check | Result |
| --- | --- |
| Dart format (package and example source/tests) | No changes required |
| Package `flutter analyze` | No issues |
| Package `flutter test` | 133 passed |
| Example `flutter analyze` | No issues |
| Example `flutter test` | 1 passed |
| Android example `flutter build apk --debug` | Passed |
| iOS example simulator build, foreground-location flag | Passed |
| Signed iPhone device build/install/launch | Passed |
| Physical iPhone front-camera capture/retake/accept | User confirmed pass; non-empty capture diagnostic confirmed |
| Physical iPhone foreground GPS permission and fix | User confirmed pass; valid-fix diagnostic confirmed |
| Current backend fixture regeneration | 34 snapshots, byte-identical |
| Current scalar contract render matrix | All 34 variants render |
| Rendered business, liveness and large-text screens | Inspected; scrolling/select interaction tested |
| Design detector on changed native UI | No findings |
| Integration guide local file links and `git diff --check` | Passed |

Tests cover legacy fixtures/callers, grants/channel separation, contract parsing,
role-based evidence, source policy, consent, access revocation, processing and
exact-key recovery, safe drafts/errors, optional diagnostics, manual review,
branding and location denial/cancellation/timeout. The fixture generator imports
pure backend contract functions: it does not load .env, bootstrap the server,
connect to MongoDB or call a provider. All new fixture identifiers are synthetic.

Package preflight passed with zero warnings and one development-version increment
hint. Published to pub.dev on 2026-11-27 from source commit `1f0f171` (release tag
`v0.2.0-dev.1`). Registry confirmation and downloaded archive validation succeeded:
37 runtime/font/guide files matched the tested source exactly, and the archive
SHA-256 matched pub.dev metadata:
`f91718d126faae70bf53f030cbfb4ccd8d00b3c50776af44da51ea4523adf78b`.

Install: `flutter pub add luliverify_flutter:^0.2.0-dev.1`.
Package: https://pub.dev/packages/luliverify_flutter/versions/0.2.0-dev.1.

## Acceptance boundaries

No paid API requests or live identity checks were made. Passing a provider contract
fixture does not prove account entitlement or provider availability.

Physical-device checks used an iPhone 16 Pro Max on iOS 27.2.1 with a signed,
local-only harness invoking the SDK's actual front-camera route and foreground
location adapter. The user confirmed capture/retake/accept and GPS passed; runtime
diagnostics independently confirmed a non-empty capture and a valid foreground
location fix. No photos or coordinates were uploaded or retained in the repository.
The harness is isolated from the shipped package/example. Audio recording is off.

Camera/GPS denial, permanent denial and cancellation have automated coverage;
the full physical denial/settings/interruption matrix was not independently run.
Browser-to-app return remains **not tested on device**: the user confirmed no
registered HTTPS return URL or Apple Universal Links configuration exists for the
example. Origin/return-link logic has automated tests; this is not proof of actual
OS domain association. Each merchant must configure and test its signed app/domain.
These checks do not establish live provider success or App Store acceptance.

Real native liveness and OTP delivery remain unavailable without their real
integrations. Simulation is never a fallback for an unexpected provider failure.
After process loss, an outstanding provider attempt whose original body is lost
can require merchant assistance; the SDK does not persist private request bodies.

The backend and React Native codebases were not modified by this SDK change.
