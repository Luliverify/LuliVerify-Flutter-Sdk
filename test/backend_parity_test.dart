import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luliverify_flutter/luliverify_flutter.dart';
import 'package:luliverify_flutter/src/presentation/design/luli_components.dart';
import 'package:luliverify_flutter/src/presentation/design/session_branding.dart';

Map<String, dynamic> data([String file = 'bvn.provider.json']) =>
    Map<String, dynamic>.from(
      jsonDecode(File('test/fixtures/current/$file').readAsStringSync())['data']
          as Map,
    );
LuliVerifySession session(Map<String, dynamic> value) =>
    LuliVerifySession.fromJson(value);

class Transport
    implements LuliVerifySessionTransport, LuliVerifyDraftTransport {
  Transport(this.value);
  Map<String, dynamic> value;
  final List<Map<String, Object?>> submitted = [];
  Map<String, Object?>? saved;
  bool ambiguous = false, closed = false;
  String? readFailure;
  @override
  Future<LuliVerifySession> read() async {
    if (readFailure != null) {
      throw LuliVerifyException(readFailure!, 'private body');
    }
    return session(value);
  }

  @override
  Future<LuliVerifySession> submit(Map<String, Object?> body) async {
    submitted.add(body);
    if (ambiguous) {
      throw const LuliVerifyException('network_error', 'Unknown result');
    }
    value = {...value, 'revision': value['revision'] + 1};
    return session(value);
  }

  @override
  Future<LuliVerifySession> cancel() async {
    value = {
      ...value,
      'status': 'cancelled',
      'revision': value['revision'] + 1,
      'currentStep': null,
      'availableSubTools': [],
    };
    return session(value);
  }

  @override
  Future<LuliVerifySession> saveInput({
    required int revision,
    required String stepId,
    required Map<String, Object?> input,
  }) async {
    saved = input;
    value = {
      ...value,
      'revision': revision + 1,
      'draftInput': {'stepId': stepId, 'input': input},
    };
    return session(value);
  }

  @override
  void dispose() {
    closed = true;
  }
}

void main() {
  final manifest = jsonDecode(
    File('test/fixtures/current/manifest.json').readAsStringSync(),
  ) as Map;
  for (final entry in manifest['entries'] as List) {
    test(
      'current backend ${entry['file']} parses and retains evidence policy',
      () {
        final s = session(data(entry['file'] as String));
        final c = s.contracts['subject']!;
        expect(c.executionSource, entry['source']);
        expect(c.toolType, entry['tool']);
        expect(c.uploads['slots'], isA<List>());
        expect(s.customerId, '690000000000000000000001');
      },
    );
  }
  testWidgets(
    'all current backend scalar contracts render without unsupported controls',
    (tester) async {
      for (final entry in manifest['entries'] as List) {
        final contract = session(data(entry['file'] as String))
            .contracts['subject']!;
        await tester.pumpWidget(
          MaterialApp(
            theme: LuliVerifyDesign.theme(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: LuliVerifyContractForm(
                  key: ValueKey(entry['file']),
                  contract: contract,
                  onSubmit: (_) async {},
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull, reason: entry['file'] as String);
      }
    },
  );
  for (final code in ['unauthorized', 'forbidden', 'not_found']) {
    test('$code erases controller snapshot and pending inputs', () async {
      final t = Transport(data());
      final c = LuliVerifySessionController(
        sessionId: t.value['id'] as String,
        transport: t,
      );
      addTearDown(c.dispose);
      await c.refresh();
      t.ambiguous = true;
      await c.submit(
        stepId: 'subject',
        idempotencyKey: 'original-erase-001',
        input: {},
      );
      expect(c.hasPendingSubmission, true);
      t.readFailure = code;
      await c.refresh();
      expect(c.session, isNull);
      expect(c.hasPendingSubmission, false);
      expect(c.requiresNewLaunch, true);
      expect(c.error!.message.contains('private'), false);
    });
  }
  test(
    'provider consent is required only by the explicit backend policy',
    () async {
      final value = data();
      value['inputContracts']['subject']['submission']['consentRequired'] =
          true;
      value['currentStep']['inputContract'] =
          value['inputContracts']['subject'];
      value['availableSubTools'][0]['inputContract'] =
          value['inputContracts']['subject'];
      final t = Transport(value);
      final c = LuliVerifySessionController(
        sessionId: value['id'] as String,
        transport: t,
      );
      addTearDown(c.dispose);
      await c.refresh();
      await expectLater(
        c.submit(
          stepId: 'subject',
          idempotencyKey: 'consent-test-001',
          input: {},
        ),
        throwsA(
          isA<LuliVerifyException>().having(
            (e) => e.code,
            'consent',
            'consent_required',
          ),
        ),
      );
      expect(t.submitted, isEmpty);
      await c.submit(
        stepId: 'subject',
        idempotencyKey: 'consent-test-001',
        input: {},
        consentAccepted: true,
      );
      expect(t.submitted.single['consentAccepted'], true);
    },
  );
  test(
    'branding fonts sizes presets and legacy fallback remain compatible',
    () {
      for (final font in [
        'Inter',
        'Arial',
        'Roboto',
        'Geist',
        'DM Sans',
        'Manrope',
      ]) {
        expect(
          LuliSessionBranding.resolve({'font': font}).fontFamily,
          contains(font),
        );
      }
      expect(
        LuliSessionBranding.resolve({'font': 'unknown'}).fontFamily,
        contains('Geist'),
      );
      for (final entry in {'sm': 32.0, 'md': 40.0, 'lg': 48.0}.entries) {
        expect(
          LuliSessionBranding.resolve({'buttonSize': entry.key}).buttonHeight,
          entry.value,
        );
      }
      for (final entry in {
        'none': 0.0,
        'sm': 6.0,
        'md': 12.0,
        'full': 9999.0,
      }.entries) {
        expect(
          LuliSessionBranding.resolve({
            'buttonRadiusPreset': entry.key,
            'buttonRadius': 4,
          }).radius,
          entry.value,
        );
      }
      expect(LuliSessionBranding.resolve({'buttonRadius': 4}).radius, 4);
      final b = LuliSessionBranding.resolve({
        'backgroundColor': '#000000',
        'textColor': '#000000',
      });
      expect(
        LuliSessionBranding.contrast(b.ink, b.background),
        greaterThanOrEqualTo(4.5),
      );
    },
  );
  test('hosted grants reject mismatched session IDs and are consumed once', () {
    final value = <String, Object?>{
      'sessionId': '670100000000000000000003',
      'ticketExpiresAt': '2099-01-01T00:00:00Z',
      'accessChannel': 'widget',
      'launchUrl':
          'https://widget.example/#sessionId=670100000000000000000003&ticket=${'a' * 43}',
    };
    final grant = LuliVerifyHostedGrant.fromJson(value);
    expect(grant.consume()['sessionId'], value['sessionId']);
    expect(grant.consume, throwsA(isA<LuliVerifyException>()));
    expect(
      () => LuliVerifyHostedGrant.fromJson({
        ...value,
        'sessionId': '670100000000000000000004',
      }),
      throwsA(isA<LuliVerifyException>()),
    );
  });
  test('metadata is optional, immutable, credential-free and tolerates new review states', () {
    final m = LuliVerifySessionMetadata.fromJson({
      'customerId': '690000000000000000000001',
      'ticket': 'private',
      'sessionToken': 'private',
      'launchUrl': 'private',
      'review': {'enabled': true, 'status': 'future_state'},
    });
    expect(m.raw.containsKey('ticket'), false);
    expect(m.raw.containsKey('sessionToken'), false);
    expect(m.raw.containsKey('launchUrl'), false);
    expect(m.review!.pending, false);
    expect(() => m.raw['x'] = true, throwsUnsupportedError);
    expect(LuliVerifySessionMetadata.fromJson({}).customerId, isNull);
  });
  test('stable workflow launch sends exactly one target and never a customer selector or browser Origin', () async {
    late Map<String, dynamic> body;
    final response = {
      'sessionId': '670100000000000000000003',
      'customerId': '690000000000000000000001',
      'accessChannel': 'native',
      'ticket': 'n' * 43,
      'ticketExpiresAt': '2099-01-01T00:00:00Z',
      'expiresAt': '2099-01-02T00:00:00Z',
      'testOnly': false,
    };
    final result = await LuliVerifyNativeSessionTransport.createLaunch(
      config: LuliVerifyConfig(apiBaseUrl: Uri.parse('https://api.example')),
      publishableKey: 'lv_pk_${'p' * 43}',
      workflowId: '670100000000000000000001',
      idempotencyKey: 'stable-launch-001',
      client: MockClient((r) async {
        body = jsonDecode(r.body) as Map<String, dynamic>;
        expect(r.headers.containsKey('Origin'), false);
        expect(r.headers.containsKey('X-Merchant-Key'), false);
        return http.Response(
          jsonEncode({'statusCode': 200, 'data': response}),
          200,
        );
      }),
    );
    expect(body['workflowId'], '670100000000000000000001');
    expect(body.containsKey('releaseId'), false);
    expect(body.containsKey('customerId'), false);
    expect(body.containsKey('externalCustomerId'), false);
    expect(result['customerId'], response['customerId']);
    await expectLater(
      LuliVerifyNativeSessionTransport.createLaunch(
        config: LuliVerifyConfig(apiBaseUrl: Uri.parse('https://api.example')),
        publishableKey: 'lv_pk_${'p' * 43}',
        workflowId: '670100000000000000000001',
        releaseId: '670100000000000000000002',
        idempotencyKey: 'invalid-launch-001',
      ),
      throwsArgumentError,
    );
  });
  test(
    'mixed liveness uses the step policy and omits scenario overrides',
    () async {
      final value = data('liveness.simulated.json')
        ..['testOnly'] = false
        ..['executionMode'] = 'auto'
        ..['providerChecks'] = ['bvn']
        ..['containsSimulatedChecks'] = true;
      final t = Transport(value);
      final c = LuliVerifySessionController(
        sessionId: value['id'] as String,
        transport: t,
      );
      addTearDown(c.dispose);
      await c.refresh();
      await c.submit(
        stepId: 'subject',
        idempotencyKey: 'mixed-liveness-001',
        input: {
          'assetIds': ['670100000000000000000005'],
        },
        simulateLiveness: true,
      );
      expect(t.submitted.single.containsKey('scenario'), false);
      expect(c.session!.testOnly, false);
    },
  );
  test('unknown provider submission retains its exact request and cannot create a fresh paid attempt', () async {
    final t = Transport(data())..ambiguous = true;
    final c = LuliVerifySessionController(
      sessionId: t.value['id'] as String,
      transport: t,
    );
    addTearDown(c.dispose);
    await c.refresh();
    await c.submit(
      stepId: 'subject',
      idempotencyKey: 'original-attempt-001',
      input: {'number': '22233344455'},
    );
    expect(c.hasPendingSubmission, true);
    expect(t.submitted, hasLength(1));
    t.value['providerSubmission'] = {
      'status': 'processing',
      'stepId': 'subject',
      'idempotencyKey': 'original-attempt-001',
      'canResubmit': false,
      'completionUnknown': true,
    };
    await c.refresh();
    expect(c.canSubmit, false);
    expect(c.canRetryPending, false);
    await expectLater(
      c.submit(
        stepId: 'subject',
        idempotencyKey: 'fresh-would-be-unsafe',
        input: {},
      ),
      throwsA(isA<LuliVerifyException>()),
    );
    expect(t.submitted, hasLength(1));
    t.value['providerSubmission'] = {
      'status': 'completed',
      'stepId': 'subject',
      'idempotencyKey': 'original-attempt-001',
      'canResubmit': true,
      'completionUnknown': false,
    };
    await c.refresh();
    expect(c.canRetryPending, true);
    t.ambiguous = false;
    await c.retryPendingSubmission();
    expect(t.submitted, hasLength(2));
    expect(t.submitted[0], t.submitted[1]);
    expect(c.hasPendingSubmission, false);
  });
  test(
    'draft saves follow the latest revision and omit sensitive values',
    () async {
      final t = Transport(data('bvn.simulated.json'));
      final c = LuliVerifySessionController(
        sessionId: t.value['id'] as String,
        transport: t,
      );
      addTearDown(c.dispose);
      await c.refresh();
      await c.saveInput(
        stepId: 'subject',
        input: {'number': '22233344455', 'image': 'private', 'otp': '123456'},
      );
      expect(t.saved!.containsKey('image'), false);
      expect(t.saved!.containsKey('otp'), false);
      expect(c.session!.revision, 1);
      await c.submit(
        stepId: 'subject',
        idempotencyKey: 'after-autosave-001',
        input: {'number': '22233344455'},
      );
      expect(t.submitted.single['revision'], 1);
    },
  );
  test('rate limit and safe machine codes survive without retaining the provider body', () async {
    final snapshot = data()..['sessionToken'] = 's' * 43;
    final t = await LuliVerifyNativeSessionTransport.connect(
      config: LuliVerifyConfig(apiBaseUrl: Uri.parse('https://api.example')),
      grant: LuliVerifyNativeGrant.fromJson({
        'sessionId': snapshot['id'],
        'ticket': 'n' * 43,
        'ticketExpiresAt': '2099-01-01T00:00:00Z',
        'accessChannel': 'native',
      }),
      client: MockClient(
        (r) async => r.method == 'POST'
            ? http.Response(
                jsonEncode({'statusCode': 200, 'data': snapshot}),
                200,
              )
            : http.Response(
                jsonEncode({
                  'code': 'provider_attempt_pending',
                  'message': 'private provider identity detail',
                }),
                429,
                headers: {'retry-after': '120'},
              ),
      ),
    );
    addTearDown(t.dispose);
    await expectLater(
      t.read(),
      throwsA(
        isA<LuliVerifyException>()
            .having(
              (e) => e.retryAfter,
              'backoff',
              const Duration(seconds: 120),
            )
            .having(
              (e) => e.backendCode,
              'safe code',
              'provider_attempt_pending',
            )
            .having((e) => e.toString().contains('private'), 'redacted', false),
      ),
    );
  });
  test(
    'version diagnostics are optional and do not authorize a workflow',
    () async {
      final config = LuliVerifyConfig(
        apiBaseUrl: Uri.parse('https://api.example'),
      );
      final info = await LuliVerifyNativeSessionTransport.deployment(
        config: config,
        client: MockClient((r) async {
          expect(r.headers.containsKey('X-Session-Token'), false);
          return http.Response(
            jsonEncode({
              'statusCode': 200,
              'data': {
                'commit': 'a' * 40,
                'versionKnown': true,
                'apiContractVersion': '1',
              },
            }),
            200,
          );
        }),
      );
      expect(info!.versionKnown, true);
      expect(
        await LuliVerifyNativeSessionTransport.deployment(
          config: config,
          client: MockClient((r) async => http.Response('unavailable', 503)),
        ),
        isNull,
      );
    },
  );
  testWidgets(
    'server native grant skips public launch and returns customer/review metadata',
    (tester) async {
      final snapshot = data()
        ..['status'] = 'completed'
        ..['revision'] = 2
        ..['currentStep'] = null
        ..['availableSubTools'] = []
        ..['sessionToken'] = 's' * 43
        ..['review'] = {'enabled': true, 'status': 'pending', 'revision': 0}
        ..['verificationOutcome'] = 'checks_completed';
      LuliVerifyResult? result;
      final paths = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await LuliVerify.launchWithGrant(
                  context,
                  grant: LuliVerifyNativeGrant.fromJson({
                    'sessionId': snapshot['id'],
                    'customerId': snapshot['customerId'],
                    'ticket': 'n' * 43,
                    'ticketExpiresAt': '2099-01-01T00:00:00Z',
                    'accessChannel': 'native',
                  }),
                  httpClientFactory: () => MockClient((r) async {
                    paths.add(r.url.path);
                    return http.Response(
                      jsonEncode({'statusCode': 200, 'data': snapshot}),
                      200,
                    );
                  }),
                );
              },
              child: const Text('Start'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
      expect(paths, ['/mobile-sessions/${snapshot['id']}/exchange']);
      expect(find.text('Submitted for review'), findsOneWidget);
      await tester.tap(find.text('Return to app'));
      await tester.pumpAndSettle();
      expect(result!.customerId, snapshot['customerId']);
      expect(result!.review!.pending, true);
      expect(result!.status, LuliVerifyResultStatus.completed);
    },
  );
  for (final style in [
    'filled',
    'outlined',
    'tonal',
    'elevated',
    'text',
    'gradient',
  ]) {
    testWidgets(
      'branding $style has pill corners and an accessible tap target',
      (tester) async {
        final theme = LuliVerifyDesign.fromBranding({
          'font': 'Manrope',
          'primaryColor': '#1D3EE3',
          'accentColor': '#13BA58',
          'buttonStyle': style,
          'buttonSize': 'sm',
          'buttonRadiusPreset': 'full',
          'buttonRadius': 24,
        });
        expect(theme.textTheme.bodyMedium!.fontFamily, contains('Manrope'));
        expect(theme.extension<LuliSessionBranding>()!.radius, 9999);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 250,
                  child: LuliButton(
                    label: 'Continue verification',
                    onPressed: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        expect(
          tester.getSize(find.byType(LuliButton)).height,
          greaterThanOrEqualTo(48),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
