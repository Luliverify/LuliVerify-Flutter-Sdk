part of 'native_session_transport.dart';

/// Only the active opted-in step may issue or submit a camera sequence.
extension CameraRequests on LuliVerifyNativeSessionTransport {
  void _checkStep(String stepId, int revision) {
    final session = initialSession;
    if (session.isTerminal ||
        session.revision != revision ||
        !offersChallenge(session, stepId)) {
      throw const LuliVerifyException(
        'conflict',
        'Refresh this step before trying again.',
      );
    }
  }

  Future<CameraSequence> issueCameraSequence(
    String stepId,
    int revision,
  ) async {
    _checkStep(stepId, revision);
    final response = await _json(
      'POST',
      'workflow-sessions/$sessionId/camera-challenges',
      {'stepId': stepId, 'revision': revision, 'challengeVersion': 2},
    );
    if (response['statusCode'] != 200) invalidContract();
    return CameraSequence.parse(jsonObject(response['data']), stepId, revision);
  }

  Future<String?> sendCameraSequence(
    CameraSequence sequence,
    List<Uint8List> frames,
  ) async {
    _checkStep(sequence.stepId, sequence.revision);
    if (frames.length < 16 ||
        frames.length > 24 ||
        frames.any(
          (f) => f.length < 4 || f.length > 40960 || f[0] != 255 || f[1] != 216,
        )) {
      invalidContract();
    }
    final response = await _send((abort) {
      final request = _ProgressMultipartRequest(
        'POST',
        _url('workflow-sessions/$sessionId/camera-challenges/${sequence.id}'),
        abortTrigger: abort,
      )..followRedirects = false;
      request.headers['X-Session-Token'] = _token ?? '';
      for (final (i, frame) in frames.indexed) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'frames',
            frame,
            filename: 'frame-$i.jpg',
            contentType: MediaType('image', 'jpeg'),
          ),
        );
      }
      return request;
    });
    final data = jsonObject(response['data']);
    final assessment = jsonObject(data['assessment']);
    if (response['statusCode'] != 200 ||
        assessment['policyVersion'] != 'camera-challenge-v2' ||
        assessment['assessmentOnly'] != true) {
      invalidContract();
    }
    if (assessment['outcome'] == 'passed' &&
        assessment['faceConsistency'] == 'consistent' &&
        assessment['reason'] == 'CHALLENGE_COMPLETED') {
      final id = jsonString(data['selfieAssetId']);
      if (!RegExp(r'^[a-f0-9]{24}$').hasMatch(id)) invalidContract();
      return id;
    }
    if (!const {'failed', 'inconclusive'}.contains(assessment['outcome']) ||
        data['selfieAssetId'] != null) {
      invalidContract();
    }
    return null;
  }
}
