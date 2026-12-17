# LuliVerify Flutter example

Use this application to try the SDK’s native and hosted presentations. It calls
`LuliVerify.launch` and lets the SDK handle verification screens and navigation.

## Run

Have your LuliVerify publishable key and permitted stable workflow ID or pinned release ID ready.
From the repository root:

```sh
flutter pub get
cd example
flutter pub get
flutter run
```

Select an available Android or iOS device, then enter your credentials on the
example screen. Use a publishable key, not a private account key. Choose the
stable workflow ID for latest-publication launches. Turn on “Pin an exact published release” to use a release ID. Draft IDs are not launch targets.

## Optional configuration file

Prepopulate the fields with a local Dart-define file:

```json
{
  "PUBLISHABLE_KEY": "YOUR_PUBLISHABLE_KEY",
  "WORKFLOW_ID": "YOUR_STABLE_WORKFLOW_ID",
  "API_BASE_URL": "https://luli-api.luliverify.io",
  "RETURN_URL": "https://app.your-domain.example/verification-return"
}
```

```sh
flutter run --dart-define-from-file=/absolute/path/to/local-sdk-config.json
```

These values are placeholders. Keep real configuration outside the repository.
Dart defines are compiled into the application, so use only public configuration;
never include passwords, private keys, session tokens, or launch tickets.

## Choose a presentation

**Native:** leave “Use hosted browser flow” off. The SDK displays the workflow
configured in LuliVerify, including its fields and evidence requirements. No
return URL is needed.

**Hosted:** turn the switch on and enter your registered HTTPS return URL. The SDK
opens the hosted verification website in the external browser. To return to your
app, configure the address as an Android App Link and iOS Universal Link for your
own domain and signed application. The field alone does not install those
associations.

See the [hosted integration guide](../doc/INTEGRATION.md#hosted-integration) and
[platform setup](../README.md#android-setup) for the required configuration.

## Handle the result

The example displays the status returned by the SDK. Native session completion
and a hosted return are different events. Use your authorized LuliVerify
integration to retrieve the verification result before making access decisions.

The launch Future belongs to the application process that opened it. If the app
restarts, restore normal app navigation and retrieve the session result separately.

## Platform configuration

Android requires API 24+; the example includes INTERNET permission. Configure the
camera and return-link behaviour appropriate to your application.

iOS requires 13.0+; the example includes camera/photo-library usage descriptions.
Use a physical device for camera capture and permission validation.

For hosted returns, add your Android intent filter and signing association file,
and your iOS Associated Domains entitlement and association file. Use the actual
package ID, signing fingerprints, Apple team ID, and bundle ID for your build.

## Validation commands

From `example/`:

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
flutter build ios --simulator --debug
```

The iOS build requires macOS/Xcode. Add your local Dart-define file to a build
command if you want prefilled fields. Run `flutter test` from the package root
for SDK contract, transport, UI, and callback tests.

## Known customers and resume

`lib/server_grant_example.dart` shows an authenticated merchant-server grant flow.
The example never asks for a merchant secret. Existing RELEASE_ID Dart defines are
still recognized as pinned releases when WORKFLOW_ID is absent. Returned customer
and review metadata is advisory; do not grant account access from an SDK callback.

## Foreground location

The example declares Android coarse/fine location and iOS when-in-use usage text.
It never requests background location. Build iOS foreground-only examples with
`BYPASS_PERMISSION_LOCATION_ALWAYS=1 flutter build ios --simulator --debug` (SPM),
or configure the corresponding plugin preprocessor flag for CocoaPods. An OS/device
location prompt appears only on workflows with coordinates and after the user taps
the location action. Test physical-device behavior before claiming readiness.

## Try two-action capture

Use the native option with a published Auto or Live workflow that enables camera assessment. After consent, tap **Start camera check**, follow the two prompts and continue with the selected selfie. The ordinary selfie fallback is available throughout capture. See the [device checklist](../doc/camera-challenge.md).
