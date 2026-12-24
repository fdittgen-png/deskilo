// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A request to put the calendar on its Alerts tab — made by the bell, the
/// `/events` path and a tapped alert row, consumed by the calendar.
///
/// Kept alive and delivered once, like the inbox tab it replaces: the
/// calendar sits in the shell's indexed stack, so a request made from another
/// tab has to survive until the switch builds it.
class CalendarAlertsRequest extends Notifier<bool> {
  @override
  bool build() => false;

  void request() => state = true;

  /// The calendar took it.
  void consume() => state = false;
}

final calendarAlertsRequestProvider =
    NotifierProvider<CalendarAlertsRequest, bool>(CalendarAlertsRequest.new);

/// The words of the calendar's address (`/calendar?view=alerts`,
/// `/calendar?view=week&mode=list`).
abstract final class CalendarAddressWords {
  static const view = 'view';
  static const mode = 'mode';
  static const member = 'member';

  /// The alerts (where `/events` lands), as a view or a mode.
  static const alerts = 'alerts';

  /// The list, as older links call it.
  static const agenda = 'agenda';
}

/// #4069 — the member `/calendar?member=ID` names (a member's "All
/// bookings"); null when it names none.
String? memberOfAddress(Map<String, String> query) {
  final id = query[CalendarAddressWords.member];
  return id == null || id.isEmpty ? null : id;
}
