import '../../core/contracts/json_contract.dart';

/// Optional, advisory metadata shared by launch grants and session snapshots.
/// Unknown server values remain available without changing session lifecycle enums.
final class LuliVerifySessionMetadata {
  LuliVerifySessionMetadata.fromJson(Object? value)
    : raw = jsonObject(
        Map.fromEntries(
          jsonObject(value).entries.where(
            (e) => const {
              'customerId',
              'workflowId',
              'releaseId',
              'executionMode',
              'testOnly',
              'containsSimulatedChecks',
              'verificationOutcome',
              'providerChecks',
              'review',
            }.contains(e.key),
          ),
        ),
      );
  final Map<String, Object?> raw;
  String? get customerId =>
      raw['customerId'] is String ? raw['customerId'] as String : null;
  String? get workflowId =>
      raw['workflowId'] is String ? raw['workflowId'] as String : null;
  String? get releaseId =>
      raw['releaseId'] is String ? raw['releaseId'] as String : null;
  String? get executionMode =>
      raw['executionMode'] is String ? raw['executionMode'] as String : null;
  bool? get testOnly =>
      raw['testOnly'] is bool ? raw['testOnly'] as bool : null;
  bool? get containsSimulatedChecks => raw['containsSimulatedChecks'] is bool
      ? raw['containsSimulatedChecks'] as bool
      : null;
  String? get verificationOutcome => raw['verificationOutcome'] is String
      ? raw['verificationOutcome'] as String
      : null;
  List<String> get providerChecks => List.unmodifiable(
    (raw['providerChecks'] is List ? raw['providerChecks'] as List : const [])
        .whereType<String>(),
  );
  LuliVerifyReview? get review =>
      raw['review'] is Map ? LuliVerifyReview.fromJson(raw['review']) : null;
}

/// A business review decision is separate from completion and identity evidence.
final class LuliVerifyReview {
  LuliVerifyReview.fromJson(Object? value) : raw = jsonObject(value);
  final Map<String, Object?> raw;
  String? get status =>
      raw['status'] is String ? raw['status'] as String : null;
  bool get enabled => raw['enabled'] == true;
  bool get pending => enabled && status == 'pending';
  int? get revision => raw['revision'] is int ? raw['revision'] as int : null;
}

/// Read-only attempt state. It never authorizes a new paid request.
final class LuliVerifyProviderSubmission {
  LuliVerifyProviderSubmission.fromJson(Object? value)
    : raw = jsonObject(value);
  final Map<String, Object?> raw;
  String? get status =>
      raw['status'] is String ? raw['status'] as String : null;
  String? get stepId =>
      raw['stepId'] is String ? raw['stepId'] as String : null;
  String? get idempotencyKey =>
      raw['idempotencyKey'] is String ? raw['idempotencyKey'] as String : null;
  bool get processing =>
      status == 'processing' || raw['completionUnknown'] == true;
  bool get canResubmit => raw['canResubmit'] == true && !processing;
}
