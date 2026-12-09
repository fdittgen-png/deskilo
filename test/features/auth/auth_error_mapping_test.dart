// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- what gotrue's answers mean to the app, apart from the repository.
import 'package:deskilo/features/auth/data/auth_error_mapping.dart';
import 'package:deskilo/features/auth/domain/auth_outcome.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('a coded refusal maps onto ours', () {
    test('a known code', () {
      final r = authResultOf(AuthApiException('x', statusCode: '400', code: ErrorCode.emailNotConfirmed.code),
          AuthRefusal.credentials);
      expect((r.outcome, r.refusal, r.trace),
          (AuthOutcome.refused, AuthRefusal.emailNotConfirmed, ErrorCode.emailNotConfirmed.code));
    });
    test("an unknown code is the operation's own refusal, never success", () {
      final r = authResultOf(const AuthApiException('x', statusCode: '400', code: 'something_new'),
          AuthRefusal.codeInvalid);
      expect((r.outcome, r.refusal, r.trace), (AuthOutcome.refused, AuthRefusal.codeInvalid, 'something_new'));
    });
    test('a weak password, whatever exception carries it', () {
      final r = authResultOf(AuthWeakPasswordException(message: 'x', statusCode: '422', reasons: const []),
          AuthRefusal.credentials);
      expect(r.refusal, AuthRefusal.weakPassword);
    });
  });

  group('a rate limit carries the server wait, when it names one', () {
    test('a 429 with the wait in its prose', () {
      final r = authResultOf(
          const AuthApiException('For security purposes, you can only request this after 47 seconds.',
              statusCode: '429'),
          AuthRefusal.credentials);
      expect((r.outcome, r.retryAfter), (AuthOutcome.rateLimited, const Duration(seconds: 47)));
    });
    test('the e-mail cooldown code without a number claims no wait', () {
      final r = authResultOf(
          AuthApiException('slow down', statusCode: '400', code: ErrorCode.overEmailSendRateLimit.code),
          AuthRefusal.credentials);
      expect((r.outcome, r.retryAfter), (AuthOutcome.rateLimited, null));
    });
  });

  test('a lost recovery session asks for a new code', () {
    expect(authResultOf(AuthSessionMissingException(), AuthRefusal.codeInvalid).outcome,
        AuthOutcome.recoveryVerificationRequired);
  });

  test('a network failure, or anything unknown, is unavailable', () {
    expect(authResultOf(AuthRetryableFetchException(statusCode: '503'), AuthRefusal.credentials).outcome,
        AuthOutcome.unavailable);
    expect(authResultOf(StateError('boom'), AuthRefusal.credentials).outcome, AuthOutcome.unavailable);
  });

  test('a plain auth exception is the unnamed refusal', () {
    final r = authResultOf(const AuthException('x', statusCode: '401'), AuthRefusal.credentials);
    expect((r.outcome, r.refusal, r.trace), (AuthOutcome.refused, AuthRefusal.credentials, '401'));
  });
}
