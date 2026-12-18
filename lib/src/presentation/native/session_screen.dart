import '../../core/errors/luliverify_exception.dart';

import 'dart:async';

import '../../platform/location_adapter.dart';

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/contracts/json_contract.dart';
import '../../core/network/native_session_transport.dart';
import '../../features/session/session_controller.dart';
import '../../features/session/workflow_session.dart';
import '../../platform/evidence_picker.dart';
import 'contract_form.dart';
import 'selfie_capture_screen.dart';
import 'challenge_screen.dart';
import '../../features/camera_challenge/challenge.dart';
import '../design/presentation_labels.dart';
import '../design/session_states.dart';
import '../design/luli_components.dart';

/// Native presenter for an existing session controller and evidence transport.
///
/// Use LuliVerify.launch for the normal owned-route integration. In this advanced
/// widget the host owns/disposes [controller], which in turn owns [transport].
/// The screen checks session identity but does not dispose host-owned resources.
class LuliVerifySessionScreen extends StatefulWidget {
  /// Creates a native session view with matching [controller] and [transport].
  ///
  /// A mismatch throws ArgumentError when state is initialized/updated.
  /// [onSessionEnded] reports terminal snapshots once per observed session ID and
  /// is advisory; it does not close the route or confirm identity. [onClose] lets
  /// the host handle dismissal/navigation.
  const LuliVerifySessionScreen({
    super.key,
    required this.controller,
    required this.transport,
    this.onSessionEnded,
    this.onClose,
    this.locationAdapter,
  });

  /// Host-owned observable controller; dispose it when its flow ends.
  final LuliVerifySessionController controller;

  /// Evidence transport for the same session, normally owned by [controller].
  final LuliVerifyNativeSessionTransport transport;

  /// Optional terminal notification scheduled after the frame.
  ///
  /// This is not merchant approval and does not automatically dismiss the view.
  final ValueChanged<LuliVerifySession>? onSessionEnded;

  /// Optional host navigation callback for close/terminal actions.
  ///
  /// The managed launcher supplies its own cancellation/confirmation handling.
  final VoidCallback? onClose;
  final LuliVerifyLocationAdapter? locationAdapter;
  @override
  State<LuliVerifySessionScreen> createState() => _SessionScreenState();
}

/// Coordinates display state, capture/upload feedback and revision refreshes.
Uri? _safeLogo(Object? value) {
  if (value is! String) return null;
  final u = Uri.tryParse(value);
  return u != null &&
          u.scheme == 'https' &&
          u.host.isNotEmpty &&
          u.userInfo.isEmpty
      ? u
      : null;
}

class _SessionScreenState extends State<LuliVerifySessionScreen>
    with WidgetsBindingObserver {
  final _picker = LuliVerifyEvidencePicker();
  String? _stepId;
  Timer? _draftTimer;
  Future<void>? _savingDraft;
  Map<String, Object?> _answers = {};
  int _formSeed = 0;
  bool _locating = false;
  late final LuliVerifyLocationAdapter _location =
      widget.locationAdapter ?? LuliVerifyDeviceLocation();
  void _answersChanged(Map<String, Object?> values) {
    _answers = Map.of(values);
    if (_boundRevision != null || _uploading) return;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted && widget.controller.canSaveDraft) {
        _savingDraft = widget.controller.saveInput(
          stepId: _stepId!,
          input: _answers,
        );
      }
    });
  }

  Future<void> _captureLocation() async {
    if (_locating) return;
    final step = _stepId;
    setState(() {
      _locating = true;
      _error = null;
    });
    try {
      final point = await _location.currentPosition();
      if (mounted && _stepId == step) {
        setState(() {
          _answers = {
            ..._answers,
            'latitude': point.latitude,
            'longitude': point.longitude,
          };
          _formSeed++;
        });
        _answersChanged(_answers);
      }
    } on LuliVerifyException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Unable to get your location. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  int? _boundRevision;
  String? _displayedStep;
  String? _slot;
  String? _documentType;
  final List<String> _assets = [];
  bool _consent = false;
  bool _uploading = false;
  double? _uploadProgress;
  bool _sendingFile = false;
  String? _error;
  String? _notified;
  String? _attemptStamp;

  @override
  void initState() {
    super.initState();
    if (widget.controller.sessionId != widget.transport.sessionId) {
      throw ArgumentError(
        'Controller and transport must belong to the same session.',
      );
    }
    WidgetsBinding.instance.addObserver(this);
    widget.controller.addListener(_changed);
    if (widget.controller.phase == LuliVerifySessionPhase.idle) {
      widget.controller.refresh();
    }
  }

  @override
  void didUpdateWidget(covariant LuliVerifySessionScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller.sessionId != widget.transport.sessionId) {
      throw ArgumentError(
        'Controller and transport must belong to the same session.',
      );
    }
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      _stepId = null;
      _displayedStep = null;
      _assets.clear();
      _boundRevision = null;
      _notified = null;
      _error = null;
      if (widget.controller.phase == LuliVerifySessionPhase.idle) {
        widget.controller.refresh();
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _draftTimer?.cancel();
      _location.cancel();
    }
    if (state == AppLifecycleState.resumed &&
        !_uploading &&
        [
          LuliVerifySessionPhase.ready,
          LuliVerifySessionPhase.failed,
        ].contains(widget.controller.phase)) {
      widget.controller.refresh();
    }
  }

  /// Schedules an advisory terminal notification without mutating during build.
  void _changed() {
    final session = widget.controller.session;
    if (session == null && widget.controller.requiresNewLaunch ||
        session?.isTerminal == true ||
        widget.controller.phase == LuliVerifySessionPhase.expired) {
      _draftTimer?.cancel();
      _answers.clear();
      _location.cancel();
    }
    if (session?.isTerminal == true && _notified != session!.id) {
      _notified = session.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onSessionEnded?.call(session);
      });
    }
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    _answers.clear();
    _location.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) => Theme(
      data: LuliVerifyDesign.fromBranding(
        widget.controller.session?.raw['branding'] is Map
            ? jsonObject(widget.controller.session!.raw['branding'])
            : null,
      ),
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          elevation: 0,
          automaticallyImplyLeading: false,
          title: Row(
            children: [
              if (_safeLogo(
                    (widget.controller.session?.raw['branding']
                        as Map?)?['logoUrl'],
                  )
                  case final Uri url)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 10),
                  child: Image.network(
                    url.toString(),
                    width: 32,
                    height: 32,
                    cacheWidth: 96,
                    fit: BoxFit.contain,
                    excludeFromSemantics: true,
                    errorBuilder: (_, error, stack) => const SizedBox.shrink(),
                  ),
                ),
              Expanded(
                child: Text(
                  widget.controller.session?.raw['branding'] is Map
                      ? (jsonObject(
                                  widget.controller.session!.raw['branding'],
                                )['displayName']
                                as String? ??
                            'LuliVerify')
                      : 'LuliVerify',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            if (widget.onClose != null)
              IconButton(
                tooltip: 'Close verification',
                onPressed: _uploading ? null : widget.onClose,
                icon: const Icon(LucideIcons.x),
              ),
            IconButton(
              tooltip: 'Refresh session',
              onPressed:
                  _uploading ||
                      [
                        LuliVerifySessionPhase.loading,
                        LuliVerifySessionPhase.submitting,
                      ].contains(widget.controller.phase)
                  ? null
                  : () => widget.controller.refresh(),
              icon: const Icon(LucideIcons.refreshCw, size: 20),
            ),
          ],
        ),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final controller = widget.controller;
              final session = controller.session;
              if (session == null && controller.requiresNewLaunch) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(controller.error!.message),
                        TextButton(
                          onPressed:
                              widget.onClose ??
                              () => Navigator.of(context).maybePop(),
                          child: const Text('Return to application'),
                        ),
                      ],
                    ),
                  ),
                );
              }
              if (session == null) {
                return Center(
                  child: controller.error == null
                      ? const CircularProgressIndicator()
                      : TextButton(
                          onPressed: controller.refresh,
                          child: const Text('Retry connection'),
                        ),
                );
              }
              if (session.isTerminal ||
                  controller.phase == LuliVerifySessionPhase.expired) {
                final expired =
                    controller.phase == LuliVerifySessionPhase.expired;
                final completed = session.status.name == 'completed';
                return LuliTerminalView(
                  expired: expired,
                  completed: completed,
                  cancelled: session.status.name == 'cancelled',
                  pendingReview: session.review?.pending ?? false,
                  executionNotice:
                      session.metadata.containsSimulatedChecks == true ||
                          session.testOnly
                      ? 'This verification includes simulated checks. The business will confirm the outcome.'
                      : null,
                  onClose:
                      widget.onClose ?? () => Navigator.of(context).maybePop(),
                );
              }
              final stepId =
                  _stepId != null && session.availableStepIds.contains(_stepId)
                  ? _stepId!
                  : session.currentStepId!;
              if (_displayedStep != stepId) {
                _draftTimer?.cancel();
                _location.cancel();
                final draft = session.raw['draftInput'];
                _answers =
                    draft is Map &&
                        draft['stepId'] == stepId &&
                        draft['input'] is Map
                    ? Map<String, Object?>.from(draft['input'] as Map)
                    : {};
                _formSeed++;
                _stepId = stepId;
                _displayedStep = stepId;
                _assets.clear();
                _boundRevision = null;
                _consent = false;
                _slot = null;
                _documentType = null;
              }
              if (_boundRevision != null &&
                  session.revision != _boundRevision) {
                _assets.clear();
                _boundRevision = null;
              }
              final challenge = offersChallenge(session, stepId);
              final contract = session.contracts[stepId]!;
              final attempts = jsonList(session.raw['results'])
                  .map(jsonObject)
                  .where((result) => result['stepId'] == stepId)
                  .toList();
              final lastAttempt = attempts.lastOrNull;
              final stamp = lastAttempt == null
                  ? null
                  : '$stepId:${lastAttempt['attempt']}';
              if (_attemptStamp != stamp) {
                _attemptStamp = stamp;
                _assets.clear();
                _boundRevision = null;
              }
              final branding = jsonObject(session.raw['branding']);
              final uploads = contract.uploads;
              final slots = jsonList(uploads['slots']).cast<String>();
              final types = jsonList(uploads['documentTypes']).cast<String>();
              if (slots.length == 1) _slot ??= slots.single;
              if (types.length == 1) _documentType ??= types.single;
              final progress = session.raw['toolProgress'] is List
                  ? jsonList(session.raw['toolProgress'])
                        .map(jsonObject)
                        .toList()
                  : <Map<String, Object?>>[];
              final finished = progress
                  .where((tool) => tool['status'] == 'completed')
                  .length;
              final face = session.raw['faceComparison'] is Map
                  ? jsonObject(session.raw['faceComparison'])
                  : null;
              final execution = jsonObject(contract.raw['execution']);
              final simulatedLiveness =
                  contract.toolType == 'liveness' && contract.isSimulated;
              final unsupported =
                  (contract.toolType == 'liveness' &&
                      !simulatedLiveness &&
                      !challenge) ||
                  (execution['otpDelivery'] == 'not_integrated' &&
                      !contract.isSimulated);
              final scenario = jsonObject(contract.submission['scenario']);
              final developerRequired =
                  !simulatedLiveness &&
                  ![
                    'none',
                    'workflow',
                    'test_runner',
                  ].contains(scenario['source']);
              final consentRequired =
                  contract.submission['consentRequired'] == true;
              final settings = jsonObject(session.raw['settings']);
              final steps = jsonList(session.raw['availableSubTools'])
                  .map(jsonObject)
                  .toList();
              final title =
                  steps.firstWhere((step) => step['id'] == stepId)['title']
                      as String? ??
                  contract.toolType;
              final description =
                  jsonObject(
                        contract.raw['presentation'] ??
                            const <String, Object?>{},
                      )['description']
                      as String? ??
                  steps.firstWhere(
                        (step) => step['id'] == stepId,
                      )['description']
                      as String?;
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      if (progress.isNotEmpty) ...[
                        Text(
                          '$finished of ${progress.length} steps complete',
                          style: TextStyle(
                            fontSize: 14,
                            color: LuliVerifyDesign.mutedColor(context),
                          ),
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: finished / progress.length,
                            minHeight: 4,
                            backgroundColor: LuliVerifyDesign.surfaceColor(
                              context,
                            ),
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 28),
                      ],
                      Text(
                        (jsonObject(
                                  contract.raw['presentation'] ??
                                      const <String, Object?>{},
                                )['title']
                                as String?) ??
                            (title == contract.toolType ||
                                    title ==
                                        contract.toolType.replaceAll('_', ' ')
                                ? presentationLabel(title)
                                : title),
                        style: const TextStyle(
                          fontSize: 30,
                          height: 1.15,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -.6,
                        ),
                      ),
                      if (description != null && description.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            description,
                            style: TextStyle(
                              fontSize: 16,
                              height: 1.5,
                              color: LuliVerifyDesign.mutedColor(context),
                            ),
                          ),
                        ),
                      if (lastAttempt != null &&
                          lastAttempt['outcome'] != 'passed')
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(switch (lastAttempt['outcome']) {
                              'mismatch' => 'Details did not match. Check your information before retrying.',
                              'unavailable' => 'The verification service is unavailable. Try again later.',
                              _ => 'The check could not be completed. Review your information before retrying.',
                            }),
                          ),
                        ),
                      const SizedBox(height: 24),
                      if (contract.toolType == 'welcome')
                        LuliWelcomeIntro(
                          documents: session.contracts.values.any(
                            (c) => [
                              'document_upload',
                              'other_document',
                            ].contains(c.toolType),
                          ),
                          selfie: session.contracts.values.any(
                            (c) =>
                                (c.uploads['slots'] as List).contains('selfie'),
                          ),
                        ),
                      if (steps.length > 1)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 20),
                          child: LuliSelect(
                            initialValue: stepId,
                            label: 'Verification option',
                            enabled: !_uploading && controller.canSubmit,
                            options: {
                              for (final step in steps)
                                step['id'] as String:
                                    step['title'] as String? ??
                                    step['type'] as String,
                            },
                            onChanged: _uploading
                                ? null
                                : (value) => setState(() => _stepId = value),
                          ),
                        ),
                      if (contract.isSimulated &&
                          ![
                            'welcome',
                            'completion',
                            'email_otp',
                            'phone_otp',
                          ].contains(contract.toolType))
                        LuliNotice(
                          simulatedLiveness
                              ? 'This is a simulated liveness check. A photo does not prove liveness.'
                              : 'This check uses simulated data. It does not verify a real identity.',
                        ),
                      if (contract.isSimulated &&
                          [
                            'email_otp',
                            'phone_otp',
                          ].contains(contract.toolType))
                        const Padding(
                          padding: EdgeInsets.only(bottom: 16),
                          child: Text(
                            'This is a simulated code check. No SMS or email is sent.',
                          ),
                        ),
                      if (unsupported)
                        const Text(
                          'This step needs a verification provider that is not available in this SDK build. Contact the service administrator.',
                        ),
                      if (developerRequired)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 20),
                          child: Text(
                            'This verification step isn’t ready yet. Contact the business for help.',
                          ),
                        ),
                      if (face != null)
                        LuliNotice(
                          face['ready'] == true
                              ? 'Your earlier document and passed liveness capture are ready for comparison.'
                              : 'Earlier evidence is missing, expired or not ready. Use the recovery action below to complete the required captures.',
                        ),
                      for (final requirement in jsonList(
                        contract.raw['evidenceRequirements'],
                      ))
                        LuliNotice(
                          jsonObject(requirement)['role'] == 'target'
                              ? 'Take a clear selfie. It will be used for face comparison after this step passes.'
                              : 'Provide a clear photo of your document. It will be reused for face comparison.',
                        ),
                      if (uploads['enabled'] == true &&
                          slots.isNotEmpty &&
                          !unsupported) ...[
                        if (slots.length > 1)
                          LuliSelect(
                            key: ValueKey('$stepId:slot'),
                            initialValue: _slot,
                            label: 'Document side',
                            enabled: !_uploading && controller.canSubmit,
                            options: presentationOptions(
                              slots,
                              uploads['slotOptions'],
                            ),
                            onChanged: _uploading
                                ? null
                                : (value) => setState(() => _slot = value),
                          ),
                        if (types.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: LuliSelect(
                              key: ValueKey('$stepId:type'),
                              initialValue: _documentType,
                              label: 'Document type',
                              enabled: !_uploading && controller.canSubmit,
                              options: presentationOptions(
                                types,
                                uploads['documentTypeOptions'],
                              ),
                              onChanged: _uploading
                                  ? null
                                  : (value) =>
                                        setState(() => _documentType = value),
                            ),
                          ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            if (!challenge)
                              LuliButton(
                                secondary: true,
                                onPressed: _uploading || !controller.canSubmit
                                    ? null
                                    : () => _capture(false),
                                icon: LucideIcons.upload,
                                label: 'Choose file',
                              ),
                            LuliButton(
                              secondary: !challenge,
                              onPressed:
                                  _uploading ||
                                      !controller.canSubmit ||
                                      (challenge && _assets.isNotEmpty)
                                  ? null
                                  : () => _capture(true),
                              icon: LucideIcons.camera,
                              label: challenge
                                  ? 'Start camera check'
                                  : 'Take photo',
                            ),
                          ],
                        ),
                        if (_uploading)
                          Padding(
                            padding: const EdgeInsets.only(top: 20),
                            child: Semantics(
                              liveRegion: true,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    !_sendingFile
                                        ? 'Preparing your file…'
                                        : _uploadProgress == 1
                                        ? 'Finishing upload…'
                                        : 'Uploading your file…',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value:
                                          _sendingFile && _uploadProgress != 1
                                          ? _uploadProgress
                                          : null,
                                      minHeight: 5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (_assets.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text('${_assets.length} file(s) uploaded'),
                          ),
                        const SizedBox(height: 20),
                      ],
                      if (consentRequired)
                        Semantics(
                          checked: _consent,
                          enabled: !_uploading && controller.canSubmit,
                          child: InkWell(
                            onTap: _uploading || !controller.canSubmit
                                ? null
                                : () => setState(() => _consent = !_consent),
                            borderRadius: BorderRadius.circular(12),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 120),
                                    width: 24,
                                    height: 24,
                                    decoration: BoxDecoration(
                                      color: _consent
                                          ? Theme.of(context)
                                                .colorScheme
                                                .primary
                                          : Colors.white,
                                      border: Border.all(
                                        color: _consent
                                            ? Theme.of(context)
                                                  .colorScheme
                                                  .primary
                                            : LuliVerifyDesign.mutedColor(
                                                context,
                                              ),
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: _consent
                                        ? const Icon(
                                            LucideIcons.check,
                                            color: Colors.white,
                                            size: 18,
                                          )
                                        : null,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      settings['consentText'] as String? ??
                                          'Consent is required',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        height: 1.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (_error != null || controller.error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              _error ?? controller.error!.message,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        ),
                      if (controller.phase == LuliVerifySessionPhase.failed)
                        TextButton(
                          onPressed: controller.requiresNewLaunch
                              ? () => Navigator.of(context).maybePop()
                              : controller.refresh,
                          child: Text(
                            controller.requiresNewLaunch
                                ? 'Return to application'
                                : 'Refresh session',
                          ),
                        ),
                      if (jsonObject(
                            session.raw['actions'],
                          )['canRecoverEvidence'] ==
                          true)
                        OutlinedButton(
                          onPressed: _uploading
                              ? null
                              : () => _evidenceOperation(() async {
                                  await widget.transport.recoverEvidence(
                                    session.revision,
                                  );
                                  _assets.clear();
                                  _boundRevision = null;
                                }),
                          child: const Text('Recapture expired evidence'),
                        ),
                      for (var i = 0; i < _assets.length; i++)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('File ${i + 1}'),
                          trailing: IconButton(
                            tooltip: 'Remove file',
                            icon: const Icon(LucideIcons.x, size: 20),
                            onPressed: _uploading
                                ? null
                                : () => _evidenceOperation(() async {
                                    final id = _assets[i];
                                    await widget.transport.removeFile(id);
                                    _assets.remove(id);
                                    _boundRevision = null;
                                  }),
                          ),
                        ),
                      if (controller.hasPendingSubmission ||
                          controller.providerProcessing ||
                          controller.providerRecoveryRequired)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              controller.providerRecoveryRequired
                                  ? 'An earlier check needs recovery. Return to the business for help resuming this verification.'
                                  : controller.providerProcessing
                                  ? 'Your check is still processing. Refresh to check its progress.'
                                  : 'The last submission could not be confirmed. Refresh before retrying the same request.',
                            ),
                            if (controller.canRetryPending)
                              LuliButton(
                                label: 'Retry original submission',
                                onPressed: () =>
                                    controller.retryPendingSubmission(),
                              ),
                            const SizedBox(height: 16),
                          ],
                        ),
                      if (contract.fields.any((f) => f.key == 'latitude') &&
                          contract.fields.any((f) => f.key == 'longitude'))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: LuliButton(
                            label: _locating
                                ? 'Getting location…'
                                : 'Use my current location',
                            busy: _locating,
                            onPressed:
                                controller.canSubmit &&
                                    !_uploading &&
                                    !_locating
                                ? _captureLocation
                                : null,
                          ),
                        ),
                      LuliVerifyContractForm(
                        key: ValueKey('$stepId:$_formSeed'),
                        initialValues: _answers,
                        onChanged: _answersChanged,
                        contract: contract,
                        continueLabel:
                            (contract.toolType == 'completion'
                                    ? branding['submitLabel']
                                    : branding['continueLabel'])
                                as String? ??
                            'Continue',
                        enabled:
                            controller.canSubmit &&
                            !_uploading &&
                            !unsupported &&
                            !developerRequired &&
                            (!consentRequired || _consent) &&
                            (uploads['required'] != true || _assets.isNotEmpty),
                        onSubmit: (input) async {
                          _draftTimer?.cancel();
                          await _savingDraft;
                          if (!mounted) return;
                          final bytes = List<int>.generate(
                            18,
                            (_) => Random.secure().nextInt(256),
                          );
                          final idempotencyKey = bytes
                              .map(
                                (byte) =>
                                    byte.toRadixString(16).padLeft(2, '0'),
                              )
                              .join();
                          await controller.submit(
                            stepId: stepId,
                            idempotencyKey: idempotencyKey,
                            simulateLiveness: simulatedLiveness,
                            input: {
                              ...input,
                              if (_assets.isNotEmpty)
                                'assetIds': List<String>.from(_assets),
                            },
                            consentAccepted: consentRequired ? _consent : null,
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        children: [
                          if (branding['privacyUrl'] is String)
                            TextButton(
                              onPressed: () =>
                                  _openLink(branding['privacyUrl'] as String),
                              child: const Text('Privacy'),
                            ),
                          if (branding['termsUrl'] is String)
                            TextButton(
                              onPressed: () =>
                                  _openLink(branding['termsUrl'] as String),
                              child: const Text('Terms'),
                            ),
                          if (branding['supportUrl'] is String)
                            TextButton(
                              onPressed: () =>
                                  _openLink(branding['supportUrl'] as String),
                              child: Text(
                                branding['supportName'] as String? ?? 'Support',
                              ),
                            ),
                        ],
                      ),
                      TextButton(
                        onPressed:
                            _uploading ||
                                controller.phase != LuliVerifySessionPhase.ready
                            ? null
                            : controller.cancel,
                        child: const Text('Cancel verification'),
                      ),
                      const LuliPoweredBy(),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ),
  );

  /// Validates role/type, captures evidence, uploads it, clears its owned buffer
  /// and refreshes authoritative session state. UI progress does not imply acceptance.
  Future<void> _capture(bool camera) async {
    final controller = widget.controller;
    final session = controller.session;
    if (session == null || _stepId == null || _slot == null) {
      setState(() => _error = 'Select the document side first.');
      return;
    }
    final contract = session.contracts[_stepId]!;
    if (contract.uploads['documentTypeRequired'] == true &&
        _documentType == null) {
      setState(() => _error = 'Select the document type first.');
      return;
    }
    if (_assets.length >= (contract.uploads['maxFiles'] as int)) {
      setState(() => _error = 'The maximum number of files has been reached.');
      return;
    }
    setState(() {
      _uploading = true;
      _sendingFile = false;
      _uploadProgress = null;
      _error = null;
    });
    try {
      final stepId = contract.stepId;
      final challenge =
          camera && _slot == 'selfie' && offersChallenge(session, stepId);
      if (challenge) {
        _draftTimer?.cancel();
        await _savingDraft;
        if (!mounted || !controller.canSubmit || _stepId != stepId) return;
        final current = controller.session!;
        if (!offersChallenge(current, stepId)) return;
        while (mounted) {
          final result = await Navigator.of(context).push<ChallengeResult>(
            MaterialPageRoute(
              builder: (_) => Theme(
                data: LuliVerifyDesign.fromBranding(
                  jsonObject(current.raw['branding']),
                ),
                child: ChallengeScreen(
                  transport: widget.transport,
                  stepId: stepId,
                  revision: current.revision,
                ),
              ),
            ),
          );
          if (!mounted ||
              result == null ||
              _stepId != stepId ||
              controller.session?.revision != current.revision) {
            return;
          }
          if (result.exit == CaptureExit.refresh) {
            await controller.refresh();
            return;
          }
          if (result.exit == CaptureExit.retry) continue;
          if (result.exit == CaptureExit.selfie) break;
          if (result.asset != null) {
            setState(() {
              _boundRevision = current.revision;
              _assets
                ..clear()
                ..add(result.asset!);
            });
          }
          return;
        }
        if (!mounted) return;
      }
      final picked = await _picker.pick(
        contract: contract,
        camera: camera,
        capture: camera && _slot == 'selfie'
            ? () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => Theme(
                    data: LuliVerifyDesign.fromBranding(
                      jsonObject(session.raw['branding']),
                    ),
                    child: const LuliSelfieCaptureScreen(),
                  ),
                ),
              )
            : null,
        assessmentFallback: challenge,
        assessmentSession: session,
        testOnlyLiveness:
            contract.isSimulated && contract.toolType == 'liveness',
      );
      if (picked == null) return;
      if (!mounted) {
        picked.bytes.fillRange(0, picked.bytes.length, 0);
        return;
      }
      try {
        setState(() => _sendingFile = true);
        final id = await widget.transport.upload(
          contract: contract,
          slot: _slot!,
          bytes: picked.bytes,
          mimeType: picked.mimeType,
          documentType: _documentType,
          onProgress: (sent, total) {
            if (mounted) {
              setState(
                () => _uploadProgress = total == 0
                    ? null
                    : (sent / total).clamp(0, 1),
              );
            }
          },
        );
        if (mounted) setState(() => _assets.add(id));
      } finally {
        picked.bytes.fillRange(0, picked.bytes.length, 0);
      }
      if (mounted) await controller.refresh();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Unable to upload. Check permissions, file type and session, then try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  /// Serializes a remove/recovery action and refreshes LuliVerify state before reuse.
  Future<void> _evidenceOperation(Future<void> Function() operation) async {
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      await operation();
      if (mounted) await widget.controller.refresh();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Unable to update evidence. Refresh the session and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  /// Opens only credential-free HTTPS branding links and sanitizes launch failure.
  Future<void> _openLink(String value) async {
    try {
      final url = Uri.parse(value);
      if (url.scheme != 'https' ||
          url.host.isEmpty ||
          url.userInfo.isNotEmpty ||
          !await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw const FormatException();
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Unable to open this link.');
    }
  }
}
