import 'dart:typed_data';

import '../../core/contracts/json_contract.dart';
import '../session/workflow_session.dart';

bool offersChallenge(LuliVerifySession session, String stepId) {
  final step = session.contracts[stepId];
  final schema = step?.raw['configurationSchema'];
  final option = schema is Map ? schema['cameraChallenge'] : null;
  final active = jsonList(session.raw['availableSubTools'])
      .whereType<Map>()
      .where((item) => item['id'] == stepId)
      .firstOrNull;
  final config = active?['configuration'];
  final enabled = config is Map && config.containsKey('cameraChallenge')
      ? config['cameraChallenge'] == 'assessment'
      : option is Map && option['value'] == 'assessment';
  return session.availableStepIds.contains(stepId) &&
      const {'auto', 'live'}.contains(session.metadata.executionMode) &&
      const {
        'nin_face',
        'nin_in_person',
        'passport_face',
        'liveness',
      }.contains(step?.toolType) &&
      enabled &&
      step!.uploads['enabled'] == true &&
      jsonList(step.uploads['slots']).contains('selfie');
}

enum Motion { neutral, left, right, blink, smile }

final class CameraSequence {
  CameraSequence._(
    this.id,
    this.actions,
    this.expires,
    this.stepId,
    this.revision,
  );
  final String id, stepId;
  final int revision;
  final List<Motion> actions;
  final DateTime expires;
  factory CameraSequence.parse(
    Map<String, Object?> data,
    String stepId,
    int revision,
  ) {
    final id = jsonString(data['challengeId']);
    final limits = jsonObject(data['frameLimits']);
    final expires = jsonString(data['expiresAt']);
    final actions = jsonList(data['actions'])
        .map(
          (a) =>
              Motion.values
                  .where((m) => m.name == a && m != Motion.neutral)
                  .firstOrNull ??
              invalidContract(),
        )
        .toList();
    if (data['challengeVersion'] != 2 ||
        !RegExp(
          r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
        ).hasMatch(id) ||
        actions.length != 2 ||
        actions.first == actions.last ||
        !expires.endsWith('Z') ||
        limits['minFrames'] != 16 ||
        limits['maxFrames'] != 24 ||
        limits['minSide'] != 160 ||
        limits['maxSide'] != 640 ||
        limits['maxFrameBytes'] != 40960) {
      invalidContract();
    }
    return CameraSequence._(
      id,
      List.unmodifiable(actions),
      DateTime.tryParse(expires) ?? invalidContract(),
      stepId,
      revision,
    );
  }
}

/// Hints guide capture only. Only the server may select a selfie.
Motion? classifyHint(List<num?>? scores) {
  if (scores == null || scores.length != 4) return null;
  final [yaw, left, right, smile] = scores;
  if (yaw == null || !yaw.isFinite) return null;
  if (yaw <= -23) return Motion.left;
  if (yaw >= 23) return Motion.right;
  if (yaw.abs() > 10 || left == null || right == null) return null;
  if (left < .35 && right < .35) return Motion.blink;
  if (left < .65 || right < .65 || smile == null) return null;
  if (smile >= .7) return Motion.smile;
  return smile <= .3 ? Motion.neutral : null;
}

/// Keep consecutive holds, including neutral separators and the last selfie.
/// A blink needs a single closed-eye frame. Other phases keep four samples.
final class CaptureProgress {
  CaptureProgress(CameraSequence sequence)
    : prompts = [
        Motion.neutral,
        sequence.actions.first,
        Motion.neutral,
        sequence.actions.last,
        Motion.neutral,
      ];
  final List<Motion> prompts;
  final frames = <Uint8List>[];
  int stage = 0, _held = 0;
  bool get complete => stage == prompts.length;
  Motion get current => prompts[stage];
  void observe(Motion? hint, Uint8List bytes, Duration elapsed) {
    if (complete || hint != current) {
      if (!complete) {
        while (_held > 0) {
          _held--;
          _wipe(frames.removeLast());
        }
      }
      _wipe(bytes);
      return;
    }
    if (stage == 4 && _held == 3 && elapsed.inMilliseconds < 3100) {
      _wipe(bytes);
      return;
    }
    frames.add(bytes);
    _held++;
    if (_held == (current == Motion.blink ? 1 : 4)) {
      stage++;
      _held = 0;
    }
  }

  void _wipe(Uint8List bytes) => bytes.fillRange(0, bytes.length, 0);
  void clear() {
    for (final b in frames) {
      _wipe(b);
    }
    frames.clear();
    _held = 0;
  }
}
