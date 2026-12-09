// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #662 — badge sign-in at a kiosk: the badge-signin function identifies a badge, then trades badge and PIN for a
// one-time hash GoTrue turns into a session; and the member's own badge PIN and badge switch. Infrastructure that
// fails answers `unavailable`, never a bad PIN (#1086). #4746 -- apart from the repository: a mixin of it.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/trace/trace_logger.dart';
import '../domain/badge_sign_in.dart';

mixin BadgeSignInCalls {
  /// The client the badge calls go through.
  SupabaseClient get badgeClient;

  /// #3675 — the enrolled kiosk's header, sent on both badge steps when this device holds one.
  Future<Map<String, String>?> Function()? get badgeHeaders;

  /// Both steps hit the same function; only the body differs. A missing deployment (404) and a
  /// dead network are the SAME answer to the caller — `unavailable` — because in both cases nothing
  /// about the badge was judged, and "wrong PIN" would send someone hunting for a mistake they did
  /// not make.
  Future<Map<String, dynamic>?> _invokeBadge(Map<String, dynamic> body) async {
    try {
      final response = await badgeClient.functions.invoke(
        'badge-signin',
        body: body,
        headers: await badgeHeaders?.call(),
      );
      final data = response.data;
      return data is Map ? Map<String, dynamic>.from(data) : null;
    } on Object catch (e, st) {
      // A refusal comes back as 200 with ok:false, so ANY failure here is infrastructure, not
      // judgement — #1086. This used to rethrow everything but a 404, which contradicted the
      // contract above and reached two call sites with no catch: the sheet's spinner stayed up
      // forever on a 500 or a dropped connection.
      TraceLogger.instance.warn(
        'auth',
        'badge-signin unreachable — answering unavailable',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }

  /// The failure the function named, defaulting to the safe one. An
  /// unrecognised reason must read as `refused`, never as success.
  BadgeSignInFailure _failureOf(Map<String, dynamic> data) =>
      data['reason'] == 'locked'
          ? BadgeSignInFailure.locked
          : BadgeSignInFailure.refused;

  Future<BadgeStepResult<BadgeIdentity>> identifyBadge(String uid) async {
    final data = await _invokeBadge({'uid': uid});
    if (data == null) {
      return const BadgeStepResult.failed(BadgeSignInFailure.unavailable);
    }
    if (data['ok'] != true) return BadgeStepResult.failed(_failureOf(data));
    return BadgeStepResult.ok(BadgeIdentity(
      displayName: data['display_name']?.toString() ?? '',
      hasAvatar: data['has_avatar'] == true,
    ));
  }

  Future<BadgeStepResult<void>> signInWithBadge({
    required String uid,
    required String pin,
  }) async {
    final data = await _invokeBadge({'uid': uid, 'pin': pin});
    if (data == null) {
      return const BadgeStepResult.failed(BadgeSignInFailure.unavailable);
    }
    if (data['ok'] != true) return BadgeStepResult.failed(_failureOf(data));
    final tokenHash = data['token_hash']?.toString();
    if (tokenHash == null || tokenHash.isEmpty) {
      return const BadgeStepResult.failed(BadgeSignInFailure.unavailable);
    }
    // The session is minted by GoTrue from a one-time hash, so the
    // tablet never holds a reusable credential. authStateChanges fires
    // on its own; the caller has nothing to store.
    try {
      await badgeClient.auth
          .verifyOTP(type: OtpType.magiclink, tokenHash: tokenHash);
    } on Object catch (e, st) {
      // #1086 — the badge was judged and accepted; only the exchange
      // failed. That is infrastructure too, and must not read as a bad
      // PIN.
      TraceLogger.instance.warn(
        'auth',
        'badge token exchange failed after an accepted badge',
        error: e,
        stackTrace: st,
      );
      return const BadgeStepResult.failed(BadgeSignInFailure.unavailable);
    }
    return const BadgeStepResult.ok(null);
  }

  Future<bool> hasBadgePin() async =>
      await badgeClient.rpc<dynamic>('has_badge_pin') == true;

  Future<void> setBadgePin(String pin) =>
      badgeClient.rpc<void>('set_badge_pin', params: {'p_pin': pin});

  Future<void> clearBadgePin() => badgeClient.rpc<void>('clear_badge_pin');

  Future<void> setBadgeAuthEnabled({
    required String badgeId,
    required bool enabled,
  }) =>
      badgeClient.rpc<void>('set_badge_auth_enabled', params: {
        'p_badge_id': badgeId,
        'p_enabled': enabled,
      });
}
