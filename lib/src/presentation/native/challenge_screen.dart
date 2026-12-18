import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/errors/luliverify_exception.dart';
import '../../core/network/native_session_transport.dart';
import '../../features/camera_challenge/challenge.dart';
import '../../platform/challenge_camera.dart';
import '../design/luli_components.dart';

enum CaptureExit { selfie, refresh, retry }

typedef ChallengeResult = ({String? asset, CaptureExit? exit});

/// Motions are in upload coordinates. Reverse horizontal cues only for display.
(String, IconData) mirroredCameraPrompt(Motion? motion, int stage) =>
    switch (motion) {
      Motion.right => ('Turn toward the left arrow', Icons.arrow_back_rounded),
      Motion.left => (
        'Turn toward the right arrow',
        Icons.arrow_forward_rounded,
      ),
      Motion.blink => (
        'Close both eyes slowly, then open them',
        Icons.visibility_off_outlined,
      ),
      Motion.smile => ('Smile and hold', Icons.sentiment_satisfied_alt),
      Motion.neutral => (
        stage == 0 ? 'Look straight ahead' : 'Face forward and relax',
        Icons.center_focus_strong,
      ),
      null => ('Preparing camera…', Icons.camera_front_outlined),
    };

class ChallengeScreen extends StatefulWidget {
  const ChallengeScreen({
    super.key,
    required this.transport,
    required this.stepId,
    required this.revision,
  });
  final LuliVerifyNativeSessionTransport transport;
  final String stepId;
  final int revision;
  @override
  State<ChallengeScreen> createState() => _ChallengeState();
}

class _ChallengeState extends State<ChallengeScreen>
    with WidgetsBindingObserver {
  final _hints = CameraHints();
  final _clock = Stopwatch();
  CameraController? _camera;
  CaptureProgress? _progress;
  CameraSequence? _sequence;
  Timer? _deadline;
  bool _processing = false,
      _ended = false,
      _sending = false,
      _retryUpload = false;
  String? _message;
  int _nextFrame = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _open();
  }

  Future<void> _open() async {
    try {
      final front = (await availableCameras()).firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
      );
      if (!mounted || _ended) return;
      final camera = CameraController(
        front,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isIOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.yuv420,
      );
      _camera = camera;
      await camera.initialize();
      if (!mounted || _ended) return;
      await camera.lockCaptureOrientation(DeviceOrientation.portraitUp);
      if (!mounted || _ended) return;
      setState(() {});
      await camera.startImageStream(_frame);
      if (!mounted || _ended) return;
      final sequence = await widget.transport.issueCameraSequence(
        widget.stepId,
        widget.revision,
      );
      if (!mounted || _ended) return;
      final remaining = sequence.expires.difference(DateTime.now());
      _deadline = Timer(
        remaining,
        () => _stop('The camera prompt expired. Please try again.'),
      );
      _clock.start();
      setState(() {
        _sequence = sequence;
        _progress = CaptureProgress(sequence);
      });
    } on LuliVerifyException catch (e) {
      _networkError(e);
    } catch (_) {
      _stop('Check camera access and try again.');
    }
  }

  void _networkError(LuliVerifyException e) {
    if (!mounted || _ended) return;
    if (const {
      'conflict',
      'unauthorized',
      'forbidden',
      'not_found',
    }.contains(e.code)) {
      _finish(CaptureExit.refresh);
    } else if (_sending &&
        const {'network_error', 'request_failed'}.contains(e.code)) {
      setState(() {
        _deadline = Timer(
          const Duration(seconds: 90),
          () => _stop('Upload expired. Start a new capture.'),
        );
        _retryUpload = true;
        _sending = false;
        _message = 'Upload interrupted. Check your connection and retry.';
      });
    } else {
      _stop('Camera guidance is unavailable. You can continue with a selfie.');
    }
  }

  Future<void> _frame(CameraImage image) async {
    final progress = _progress;
    if (!mounted ||
        _ended ||
        _processing ||
        progress == null ||
        progress.complete ||
        _clock.elapsedMilliseconds < _nextFrame) {
      return;
    }
    _processing = true;
    final elapsed = _clock.elapsed;
    _nextFrame =
        elapsed.inMilliseconds + (progress.current == Motion.blink ? 80 : 210);
    Uint8List? pending;
    try {
      final bytes = pending = await encodeCameraFrame(
        image,
        _camera!.description.sensorOrientation,
      );
      if (!mounted || _ended) return;
      final hint = await _hints.observe(bytes);
      if (!mounted || _ended) return;
      final old = progress.stage;
      progress.observe(hint, bytes, elapsed);
      pending = null;
      if (progress.complete) {
        _deadline?.cancel();
        setState(() => _sending = true);
        await _release();
        if (mounted && !_ended) await _submit();
      } else if (old != progress.stage) {
        setState(() {});
      }
    } catch (_) {
      _stop('Unable to guide capture. Try again or take a selfie.');
    } finally {
      pending?.fillRange(0, pending.length, 0);
      _processing = false;
    }
  }

  Future<void> _submit() async {
    _deadline?.cancel();
    setState(() {
      _sending = true;
      _retryUpload = false;
      _message = null;
    });
    try {
      final asset = await widget.transport.sendCameraSequence(
        _sequence!,
        _progress!.frames,
      );
      if (!mounted || _ended) return;
      if (asset == null) {
        _stop('Try the movements again or continue with a selfie.');
        return;
      }
      _ended = true;
      _progress?.clear();
      Navigator.pop<ChallengeResult>(context, (asset: asset, exit: null));
    } on LuliVerifyException catch (e) {
      _networkError(e);
    } catch (_) {
      _stop('Unable to complete capture. Please try again.');
    }
  }

  Future<void>? _cleanup;
  Future<void> _release() => _cleanup ??= _closeCamera();

  Future<void> _closeCamera() async {
    final camera = _camera;
    _camera = null;
    try {
      if (camera?.value.isStreamingImages == true) {
        await camera!.stopImageStream();
      }
    } catch (_) {}
    try {
      await camera?.dispose();
    } catch (_) {}
    await _hints.close();
  }

  void _stop(String message) {
    if (!mounted || _ended) return;
    _ended = true;
    _deadline?.cancel();
    _progress?.clear();
    unawaited(_release());
    setState(() {
      _message = message;
      _sending = false;
      _retryUpload = false;
    });
  }

  void _finish(CaptureExit exit) {
    _ended = true;
    _deadline?.cancel();
    _progress?.clear();
    unawaited(_release());
    Navigator.pop<ChallengeResult>(context, (asset: null, exit: exit));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && !_sending) {
      _stop('Camera paused. Restart to capture a fresh sequence.');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ended = true;
    _deadline?.cancel();
    _progress?.clear();
    unawaited(_release());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    final camera = _camera;
    final color = Theme.of(context).colorScheme.primary;
    final stage = progress?.stage ?? 0;
    final (text, icon) = mirroredCameraPrompt(
      progress == null || progress.complete ? null : progress.current,
      stage,
    );
    return PopScope(
      canPop: !_sending,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Camera check'),
          automaticallyImplyLeading: !_sending,
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  if (_message != null) ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(_message!, textAlign: TextAlign.center),
                    ),
                    const SizedBox(height: 24),
                    LuliButton(
                      label: _retryUpload ? 'Retry upload' : 'Try again',
                      onPressed: _retryUpload
                          ? _submit
                          : () => _finish(CaptureExit.retry),
                    ),
                  ] else if (_sending) ...[
                    const CircularProgressIndicator(),
                    const SizedBox(height: 20),
                    const Text('Sending your capture…'),
                  ] else ...[
                    Text(
                      stage == 0
                          ? 'Get ready'
                          : stage == 4
                          ? 'Finish in the centre'
                          : 'Movement ${stage <= 1 ? 1 : 2} of 2',
                    ),
                    const SizedBox(height: 24),
                    SizedBox.square(
                      dimension:
                          MediaQuery.sizeOf(context).width.clamp(200.0, 300.0) -
                          40,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(9),
                            child: ClipOval(
                              child: camera?.value.isInitialized == true
                                  ? FittedBox(
                                      fit: BoxFit.cover,
                                      child: SizedBox(
                                        width:
                                            camera!.value.previewSize!.height,
                                        height: camera.value.previewSize!.width,
                                        // The front-camera preview is already mirrored.
                                        child: CameraPreview(camera),
                                      ),
                                    )
                                  : const ColoredBox(color: Colors.black12),
                            ),
                          ),
                          TweenAnimationBuilder<double>(
                            duration: const Duration(milliseconds: 320),
                            tween: Tween(end: (stage + 1) / 5),
                            builder: (_, v, _) => CircularProgressIndicator(
                              value: v,
                              strokeCap: StrokeCap.round,
                              backgroundColor: color.withValues(alpha: .12),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        icon,
                        key: ValueKey(icon),
                        textDirection: TextDirection.ltr,
                        color: color,
                        size: 42,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        text,
                        style: Theme.of(context).textTheme.titleLarge,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Keep your phone upright and your face inside the circle. Capture is automatic.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (!_sending)
                    Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: TextButton(
                        onPressed: () => _finish(CaptureExit.selfie),
                        child: const Text('Use a selfie instead'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
