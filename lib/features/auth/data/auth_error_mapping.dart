// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What gotrue's answers mean to the app: a coded refusal maps onto ours, a rate limit carries the server's own
// wait, a lost recovery session asks for a new code, a network failure is unavailable -- never success, and never
// a distinction the server did not make. #4746 -- apart from the repository that calls gotrue.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/auth_outcome.dart';

/// gotrue's coded refusals → ours, pinned to the SDK's own [ErrorCode]
/// constants. A code absent here reads as the operation's unnamed
/// refusal: it must never pass for success, and must not invent a
/// distinction the server did not make.
final Map<String, AuthRefusal> _refusalByCode = {
  ErrorCode.emailNotConfirmed.code: AuthRefusal.emailNotConfirmed,
  ErrorCode.signupDisabled.code: AuthRefusal.providerDisabled,
  ErrorCode.emailProviderDisabled.code: AuthRefusal.providerDisabled,
  ErrorCode.providerDisabled.code: AuthRefusal.providerDisabled,
  ErrorCode.otpDisabled.code: AuthRefusal.providerDisabled,
  ErrorCode.userAlreadyExists.code: AuthRefusal.alreadyRegistered,
  ErrorCode.emailExists.code: AuthRefusal.alreadyRegistered,
  ErrorCode.otpExpired.code: AuthRefusal.codeInvalid,
  ErrorCode.badCodeVerifier.code: AuthRefusal.codeInvalid,
  ErrorCode.flowStateNotFound.code: AuthRefusal.codeInvalid,
  ErrorCode.flowStateExpired.code: AuthRefusal.codeInvalid,
  ErrorCode.weakPassword.code: AuthRefusal.weakPassword,
};

/// The outcome an SDK exception stands for; [unnamed] is the operation's own refusal for a code not mapped.
AuthResult authResultOf(Object e, AuthRefusal unnamed) {
  if (e is AuthWeakPasswordException) {
    return AuthResult.refused(
      AuthRefusal.weakPassword,
      trace: ErrorCode.weakPassword.code,
    );
  }
  if (e is AuthRetryableFetchException) {
    return AuthResult.unavailable(trace: e.statusCode ?? 'network');
  }
  if (e is AuthSessionMissingException) {
    // The recovery session is gone; only a new code opens another.
    return const AuthResult.recoveryVerificationRequired();
  }
  if (e is AuthApiException) {
    final code = e.code;
    if (e.statusCode == '429' ||
        code == ErrorCode.overEmailSendRateLimit.code ||
        code == ErrorCode.overRequestRateLimit.code) {
      return AuthResult.rateLimited(
        retryAfter: _retryAfterIn(e.message),
        trace: code ?? '429',
      );
    }
    return AuthResult.refused(
      _refusalByCode[code] ?? unnamed,
      trace: code ?? e.statusCode,
    );
  }
  if (e is AuthException) {
    return AuthResult.refused(unnamed, trace: e.statusCode ?? 'auth');
  }
  return AuthResult.unavailable(trace: e.runtimeType.toString());
}

/// gotrue names its e-mail cooldown only in prose — "For security
/// purposes, you can only request this after 47 seconds." A number
/// found there is the server's own wait; none found is no claim.
Duration? _retryAfterIn(String message) {
  final seconds = RegExp(r'after (\d+) seconds').firstMatch(message);
  return seconds == null ? null : Duration(seconds: int.parse(seconds[1]!));
}
