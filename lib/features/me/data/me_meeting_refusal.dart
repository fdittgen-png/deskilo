// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4806 -- what a meeting refusal's detail says (1150: `{"reason": …, "guest": …}`; an older server sends the reason as
// a word), read once here so the commands switch on a value, never on the server's words.
import 'dart:convert';

import '../../../core/trace/trace_logger.dart';

/// Why a meeting was refused, as far as the app tells them apart.
enum MeMeetingRefusalReason {
  guestUnavailable,
  guestInvitationsCap,
  meetingCount,
  meetingPast,

  /// A reason this app does not tell apart.
  other,
}

/// The reason and the guest a refusal's [details] name.
({MeMeetingRefusalReason reason, String? guest}) meMeetingRefusalOf(
  String? details,
) {
  String? word = details;
  String? guest;
  try {
    final j = details == null ? null : jsonDecode(details);
    if (j is Map) {
      word = j['reason'] as String?;
      guest = j['guest'] as String?;
    }
  } on FormatException catch (e, st) {
    // an older server's detail is a word, not JSON
    TraceLogger.instance.log(
      TraceLevel.debug,
      'me',
      'meeting refusal detail is a word',
      error: e,
      stackTrace: st,
    );
  }
  final reason = switch (word) {
    'guest_unavailable' => MeMeetingRefusalReason.guestUnavailable,
    'guest_invitations_cap' => MeMeetingRefusalReason.guestInvitationsCap,
    'meeting_count' => MeMeetingRefusalReason.meetingCount,
    'meeting_past' => MeMeetingRefusalReason.meetingPast,
    _ => MeMeetingRefusalReason.other,
  };
  return (reason: reason, guest: guest);
}
