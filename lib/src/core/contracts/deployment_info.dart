import 'json_contract.dart';

/// Optional deployment diagnostics, never an authorization or availability gate.
final class LuliVerifyDeploymentInfo {
  LuliVerifyDeploymentInfo.fromJson(Object? value) : raw = jsonObject(value);
  final Map<String, Object?> raw;
  String? get commit {
    final c = raw['commit'];
    return c is String && RegExp(r'^[a-f0-9]{40}$').hasMatch(c) ? c : null;
  }

  bool get versionKnown => raw['versionKnown'] == true && commit != null;
  String? get apiContractVersion => raw['apiContractVersion'] is String
      ? raw['apiContractVersion'] as String
      : null;
  String? get backendVersion =>
      raw['backendVersion'] is String ? raw['backendVersion'] as String : null;
}
