import 'package:flutter/widgets.dart';
import 'package:luliverify_flutter/luliverify_flutter.dart';

/// The host supplies an authenticated call to its own backend, not a merchant key.
/// That backend binds its user and chooses externalCustomerId/customerId securely.
Future<LuliVerifyResult?> verifyKnownCustomer(
  BuildContext context,
  Future<Map<String, Object?>> Function() requestGrant,
) async {
  final data = await requestGrant();
  if (!context.mounted) return null;
  return LuliVerify.launchWithGrant(
    context,
    grant: LuliVerifyNativeGrant.fromJson(data),
  );
}

/// Also works for a hosted grant issued by the host application's backend.
Future<LuliVerifyResult?> verifyKnownCustomerHosted(
  BuildContext context,
  Future<Map<String, Object?>> Function() requestGrant,
  Uri registeredReturnUrl,
) async {
  final data = await requestGrant();
  if (!context.mounted) return null;
  return LuliVerify.launchHostedGrant(
    context,
    grant: LuliVerifyHostedGrant.fromJson(data),
    returnUrl: registeredReturnUrl,
  );
}
