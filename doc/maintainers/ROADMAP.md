# Delivery Status

Implemented in this repository:
- Native backend launch/exchange channel, resume and browser/native separation.
- Typed backend parsers and revision-safe session orchestration.
- Native HTTP and multipart transport, expiry/cancellation/recovery primitives.
- Native scalar forms, consent, basic camera and document selection.
- Hosted browser launch and explicit app-return validation.
- Single-call publishable-key native/hosted launcher and Android/iOS example.
- Scoped backend branding, bundled fonts and Lucide outline icons.
- Stable workflow targets with backward-compatible pinned releases.
- Managed server grants/resume and optional customer/review/execution metadata.
- Per-step mixed execution policy, exact-key provider recovery and safe errors.
- Revision-aware scalar drafts and cancellable foreground location.
- Current synthetic contract matrix generated from backend 7d07651.

Before production release:
- Confirm the target backend supports the documented contracts and exercise merchant authorization.
- Integrate provider-supported native liveness and actual OTP delivery.
- Test physical-device capture, denied permissions, interruption and recovery.
- Configure and test each merchant app's OS-verified app/universal links.
- Validate privacy disclosures, license and device/version compatibility matrix.
- Apply the shared contract matrix to React Native in a separate SDK update.

Development version 0.2.0-dev.1 supports backend-selected provider and simulated
checks. Unit tests use synthetic data; builds do not prove provider availability or
production readiness. The earlier 0.1.0-dev.1 pub.dev package is separate from this
repository update. Publishing a new package requires its own release step.
