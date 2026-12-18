import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:luliverify_flutter/luliverify_flutter.dart';
import 'package:luliverify_flutter/src/core/network/native_session_transport.dart'
    show CameraRequests;
import 'package:luliverify_flutter/src/features/camera_challenge/challenge.dart';
import 'package:luliverify_flutter/src/platform/challenge_camera.dart';

import 'native_transport_test.dart' show config, grant;

import 'package:luliverify_flutter/src/presentation/native/challenge_screen.dart';

const challenge = {
  'challengeVersion': 2,
  'challengeId': 'b5685948-2e42-4ff7-91e2-96042fc39fd3',
  'actions': ['right', 'blink'],
  'expiresAt': '2099-01-01T00:00:00.000Z',
  'frameLimits': {
    'minFrames': 16,
    'maxFrames': 24,
    'maxFrameBytes': 40960,
    'minSide': 160,
    'maxSide': 640,
  },
};
Map<String, dynamic> fixture({String mode = 'auto', bool enabled = true}) {
  final json = jsonDecode(
    File('test/fixtures/liveness_session.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final data = json['data'];
  data['sessionToken'] = 's' * 43;
  data['executionMode'] = mode;
  final contract = data['inputContracts']['liveness'];
  if (enabled) {
    contract['configurationSchema']['cameraChallenge'] = {
      'value': 'assessment',
    };
  }
  data['currentStep']['inputContract'] = contract;
  data['availableSubTools'][0]['inputContract'] = contract;
  return json;
}

void main() {
  test('mirrored arrows guide the opposite screen side without changing detector coordinates', () {
    expect(mirroredCameraPrompt(classifyHint([-28, null, null, null]), 1), (
      'Turn toward the right arrow',
      Icons.arrow_forward_rounded,
    ));
    expect(mirroredCameraPrompt(classifyHint([28, null, null, null]), 3), (
      'Turn toward the left arrow',
      Icons.arrow_back_rounded,
    ));
    expect(mirroredCameraPrompt(Motion.smile, 1).$1, 'Smile and hold');
    expect(mirroredCameraPrompt(Motion.blink, 3).$1, contains('both eyes'));
    expect(
      mirroredCameraPrompt(Motion.neutral, 2).$1,
      'Face forward and relax',
    );
  });
  test(
    'fixed Liveness reads active configuration without a builder toggle',
    () async {
      final json = fixture(enabled: false);
      for (final step in [
        json['data']['currentStep'],
        json['data']['availableSubTools'][0],
      ]) {
        step['configuration'] = {'cameraChallenge': 'assessment'};
      }
      final session = LuliVerifySession.fromResponse(json);
      expect(offersChallenge(session, 'liveness'), isTrue);
      expect(
        await LuliVerifyEvidencePicker().pick(
          contract: session.contracts['liveness']!,
          camera: true,
          assessmentFallback: true,
          assessmentSession: session,
          capture: () async => null,
        ),
        isNull,
      );
      json['data']['executionMode'] = 'test';
      expect(
        offersChallenge(LuliVerifySession.fromResponse(json), 'liveness'),
        isFalse,
      );
    },
  );

  test('Auto can contain simulated checks. Explicit Test and unconfigured steps keep old paths', () {
    for (final mode in ['auto', 'live', 'test', 'unknown']) {
      for (final enabled in [true, false]) {
        final session = LuliVerifySession.fromResponse(
          fixture(mode: mode, enabled: enabled),
        );
        expect(
          offersChallenge(session, 'liveness'),
          enabled && ['auto', 'live'].contains(mode),
        );
        expect(offersChallenge(session, 'welcome'), false);
      }
    }
  });
  test('guidance handles two eyes, head turns, smiles, and unknown states', () {
    expect(classifyHint(null), null);
    expect(classifyHint([0, 1, 1, 0]), Motion.neutral);
    expect(classifyHint([0, .1, 1, 0]), null);
    expect(classifyHint([0, 0, 0, 0]), Motion.blink);
    expect(classifyHint([0, 1, 1, .95]), Motion.smile);
    expect(classifyHint([-28, null, null, null]), Motion.left);
    expect(classifyHint([27, null, null, null]), Motion.right);
  });
  test('reject unsupported sequences and unsafe paths', () {
    for (final patch in [
      {
        'actions': ['right', 'right'],
      },
      {
        'actions': ['jump', 'left'],
      },
      {'challengeVersion': 1},
      {'challengeId': '../files'},
      {'frameLimits': {}},
    ]) {
      expect(
        () => CameraSequence.parse({...challenge, ...patch}, 'liveness', 0),
        throwsA(isA<LuliVerifyException>()),
      );
    }
  });
  for (final a in ['left', 'right', 'smile', 'blink']) {
    for (final b in ['left', 'right', 'smile', 'blink'].where((b) => b != a)) {
      test('ordered $a then $b with neutral separators and memory cleanup', () {
        final progress = CaptureProgress(
          CameraSequence.parse(
            {
              ...challenge,
              'actions': [a, b],
            },
            'liveness',
            0,
          ),
        );
        final first = Uint8List.fromList([4]);
        progress.observe(Motion.neutral, first, Duration.zero);
        progress.observe(null, Uint8List(1), Duration.zero);
        expect(first.single, 0);
        expect(progress.frames, isEmpty);
        var ticks = 0;
        while (!progress.complete && ticks < 25) {
          progress.observe(
            progress.current,
            Uint8List.fromList([ticks]),
            Duration(milliseconds: 220 * ticks++),
          );
        }
        expect(progress.complete, true);
        expect(progress.frames.length, [a, b].contains('blink') ? 17 : 20);
        final copy = List.of(progress.frames);
        progress.clear();
        expect(copy.every((f) => f.single == 0), true);
      });
    }
  }
  test(
    'BGRA unmirrors padded rows and YUV respects chroma strides and rotation',
    () {
      final bgra = Uint8List(804 * 160);
      for (var y = 0; y < 160; y++) {
        for (var x = 0; x < 100; x++) {
          bgra[804 * y + x * 4 + 2] = 255;
        }
      }
      final jpeg = encodeSensorFrame((
        width: 200,
        height: 160,
        mirrored: true,
        rotation: 0,
        planes: [(bytes: bgra, stride: 804, step: 4)],
      ));
      expect(jpeg.length, lessThanOrEqualTo(40960));
      final image = img.decodeJpg(jpeg)!;
      expect(image.getPixel(180, 40).r, greaterThan(230));
      expect(image.getPixel(10, 40).r, lessThan(15));
      final chroma = (
        bytes: Uint8List(202 * 80)..fillRange(0, 202 * 80, 128),
        stride: 202,
        step: 2,
      );
      final rotated = img.decodeJpg(
        encodeSensorFrame((
          width: 200,
          height: 160,
          mirrored: false,
          rotation: 270,
          planes: [
            (bytes: Uint8List(204 * 160), stride: 204, step: 1),
            chroma,
            chroma,
          ],
        )),
      )!;
      expect([rotated.width, rotated.height], [160, 200]);
    },
  );
  test('start after exchange, retry same ordered multipart, only accept bound consistent pass', () async {
    var sends = 0;
    const asset = '670100000000000000000099';
    final transport = await LuliVerifyNativeSessionTransport.connect(
      config: config,
      grant: grant(),
      client: MockClient((request) async {
        if (request.url.path.endsWith('/exchange')) {
          return http.Response(jsonEncode(fixture()), 200);
        }
        expect(request.headers['X-Session-Token'], 's' * 43);
        expect(request.headers.containsKey('Origin'), false);
        expect(request.followRedirects, false);
        if (request.url.path.endsWith('/camera-challenges')) {
          expect(jsonDecode(request.body), {
            'stepId': 'liveness',
            'revision': 0,
            'challengeVersion': 2,
          });
          return http.Response(
            jsonEncode({'statusCode': 200, 'data': challenge}),
            200,
          );
        }
        expect(
          request.url.path.endsWith(
            '/camera-challenges/${challenge['challengeId']}',
          ),
          true,
        );
        final body = latin1.decode(request.bodyBytes);
        expect('name="frames"'.allMatches(body).length, 16);
        expect(
          body.indexOf('frame-0.jpg'),
          lessThan(body.indexOf('frame-15.jpg')),
        );
        sends++;
        if (sends == 1) throw http.ClientException('connection lost');
        return http.Response(
          jsonEncode({
            'statusCode': 200,
            'data': {
              'assessment': {
                'policyVersion': 'camera-challenge-v2',
                'assessmentOnly': true,
                'outcome': sends == 4 ? 'failed' : 'passed',
                'reason': sends == 4
                    ? 'FACE_IDENTITY_CHANGED'
                    : 'CHALLENGE_COMPLETED',
                'faceConsistency': sends >= 3 ? 'mismatch' : 'consistent',
              },
              'selfieAssetId': sends == 4 ? null : asset,
            },
          }),
          200,
        );
      }),
    );
    addTearDown(transport.dispose);
    await expectLater(
      transport.issueCameraSequence('liveness', 1),
      throwsA(isA<LuliVerifyException>()),
    );
    final seq = await transport.issueCameraSequence('liveness', 0);
    final frames = List.generate(
      16,
      (i) => Uint8List.fromList([255, 216, i, 255, 217]),
    );
    await expectLater(
      transport.sendCameraSequence(seq, frames.take(15).toList()),
      throwsA(isA<LuliVerifyException>()),
    );
    await expectLater(
      transport.sendCameraSequence(seq, frames),
      throwsA(isA<LuliVerifyException>()),
    );
    expect(await transport.sendCameraSequence(seq, frames), asset);
    await expectLater(
      transport.sendCameraSequence(seq, frames),
      throwsA(isA<LuliVerifyException>()),
    );
    expect(await transport.sendCameraSequence(seq, frames), null);
  });
  testWidgets(
    'assessment displays a camera-only action for opted-in native steps',
    (tester) async {
      final json = fixture();
      Map<String, dynamic>? submission;
      final transport = await LuliVerifyNativeSessionTransport.connect(
        config: config,
        grant: grant(),
        client: MockClient((request) async {
          if (request.url.path.endsWith('/steps')) {
            submission = jsonDecode(request.body) as Map<String, dynamic>;
          }
          return http.Response(jsonEncode(json), 200);
        }),
      );
      final controller = LuliVerifySessionController(
        sessionId: transport.sessionId,
        transport: transport,
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: LuliVerifySessionScreen(
            controller: controller,
            transport: transport,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Start camera check'), findsOneWidget);
      expect(find.text('Choose file'), findsNothing);
      final cameraButton = find.text('Start camera check');
      await tester.ensureVisible(cameraButton);
      await tester.tap(cameraButton);
      await tester.pumpAndSettle();
      expect(find.text('Use a selfie instead'), findsOneWidget);
      // Inject the server-selected route result at the presenter boundary.
      const id = '670100000000000000000099';
      Navigator.of(tester.element(find.text('Use a selfie instead')))
          .pop<ChallengeResult>((asset: id, exit: null));
      await tester.pumpAndSettle();
      final submit = find.text('Continue');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(submission?['input']['assetIds'], [id]);
      expect(submission?['revision'], 0);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
}
