# Native camera challenge

The SDK requests a two-action assessment for an opted-in selfie step in an Auto or Live session. The host app keeps its existing native launch call. Hosted mode delegates capture to the browser.

## Enable it

1. Use an updated backend with multi-action support. New Liveness releases include the assessment automatically. For NIN with selfie (including the legacy alias) or Passport with face match, publish with `configuration.cameraChallenge` set to `"assessment"`.
2. Allow the app to use the front camera. Keep the iOS camera usage description and Android camera permission. No microphone permission is used by this feature. Use a full native rebuild after upgrading. Hot reload cannot register the new plugin.
3. Start a new native verification against that publication. After consent, select **Start camera check**. Use a physical device in portrait orientation.

Explicit Test sessions and steps without the option keep their existing behaviour. A mixed Auto session may still identify a tool as simulated. The camera assessment does not change the tool's execution source.

## Customer flow

Keep the face inside the guide. The server selects two distinct actions from turning left, turning right, blinking and smiling. Follow the arrow on the mirrored preview, hold each movement briefly, and return to a neutral expression between movements and at the end. For the blink prompt, close both eyes slowly and reopen them.

Only the preview is mirrored. A server left turn displays a right arrow and a right turn displays a left arrow. Detection and upload share the same upright, unmirrored JPEGs. On both platforms, test both directions with a real front camera and check that the prompt advances when following the arrow.

Android uses the bundled ML Kit face detection library for local prompts. iOS uses Vision and Core Image. Neither client estimates identity or assigns a verification outcome. Frame conversion and JPEG compression run off the UI isolate. There is no audio, video file, or persistent streaming connection. The SDK sends selected camera frames to LuliVerify. Include this processing in your user notice.

After the front camera stream starts, the SDK requests version 2 using the current step and revision. During capture it retains a bounded set of ordered JPEGs in memory, with a maximum of 40 KiB each. It submits a single multipart request using the session token. No merchant secrets or separate model configuration are required in the app.

## Recovery and results

- A successful assessment reuses the returned selfie asset as the sole image in the ordinary step submission. The SDK pauses draft writes while that asset is bound to the current revision.
- An interrupted upload offers an explicit retry with the same ordered bytes and challenge ID. Expired or stale attempts require a new capture or a session refresh. Returning from the background during capture requires restarting.
- If the assessment is unavailable, unsuccessful, or the customer cannot perform an action, **Use a selfie instead** opens the ordinary camera. It does not grant a passing assessment. A required selfie still requires camera permission.
- The merchant backend can inspect the saved step's `details.cameraAssessment` for `policyVersion`, `assessmentOnly`, `outcome`, `faceConsistency` and `selfieBound`. A submitted fallback may have no camera assessment. A consistent face alone proves neither liveness nor identity. Use server results for the overall decision.
- Do not log or persist tokens, customer images, or raw responses. Challenge frames stay in memory until submission, cancellation or timeout. The server's ordinary evidence retention applies to the selected selfie.

## Device acceptance checklist

Use a consented test workflow. Validate the preview and both turn directions, smile and blink on physical iOS and Android devices. Test camera denial, pause/resume, slow network, interrupted submission and fallback. Confirm a successful run saves `camera-challenge-v2` with `faceConsistency: consistent` and `selfieBound: true` on the merchant side. Test a non-opted-in workflow and hosted launch separately. A local prompt advancing only indicates that the device collected a sample.
