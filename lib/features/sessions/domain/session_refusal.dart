// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 (studio S3) -- a refused booking command, as the server raises it (1078): the code and the reason its detail
// names. Pure: the detail may be a JSON text, a map, or anything else, and an unknown code or reason is named, never
// thrown.
import 'dart:convert';

import 'session_booking_refusal.dart';

/// What a refused booking command was refused for.
enum SessionRefusalKind {
  /// DKO08: the booking, the reason naming why.
  booking('DKO08'),

  /// DKO09: no such booking for this person.
  cancel('DKO09'),

  /// DKO10: the request id was sent before for something else.
  requestReused('DKO10'),

  /// DKN01: the sessions are off in this business.
  off('DKN01'),

  /// Any other code: not a refusal of a booking.
  other('');

  const SessionRefusalKind(this.code);

  final String code;
}

/// A refusal of a booking command.
class SessionRefusal {
  const SessionRefusal(this.kind, this.reason);

  /// The refusal [code] and [details] name. [details] as the server sent it: `{"reason": "full"}` as text or a map.
  factory SessionRefusal.of(String? code, Object? details) => SessionRefusal(
    SessionRefusalKind.values.where((k) => k != SessionRefusalKind.other && k.code == code).firstOrNull ??
        SessionRefusalKind.other,
    SessionBookingRefusal.of(_reason(details)),
  );

  final SessionRefusalKind kind;

  /// The reason of a [SessionRefusalKind.booking]; [SessionBookingRefusal.notBookable] when none is named.
  final SessionBookingRefusal reason;

  /// The session is full, and the person may still be offered the waiting list.
  bool get full => kind == SessionRefusalKind.booking && reason == SessionBookingRefusal.full;

  static String? _reason(Object? details) {
    var value = details;
    if (value is String) {
      try {
        value = jsonDecode(value);
      } on FormatException {
        // trace-exempt: a detail that is not JSON names no reason
        return null;
      }
    }
    return value is Map && value['reason'] is String ? value['reason'] as String : null;
  }
}
