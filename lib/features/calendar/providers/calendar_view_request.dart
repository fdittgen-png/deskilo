// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/widgets.dart' show BuildContext, VoidCallback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ui/calendar/calendar_view.dart';

/// A request to put the calendar hub on its Alerts view — made by the bell,
/// the `/events` path and a tapped alert row, consumed by the hub.
///
/// Kept alive and delivered once, like the inbox tab it replaces: the hub
/// sits in the shell's indexed stack, so a request made from another tab has
/// to survive until the switch builds it.
class CalendarAlertsRequest extends Notifier<bool> {
  @override
  bool build() => false;

  void request() => state = true;

  /// The hub took it.
  void consume() => state = false;
}

final calendarAlertsRequestProvider =
    NotifierProvider<CalendarAlertsRequest, bool>(CalendarAlertsRequest.new);

/// The words of the calendar's address (`/calendar?view=alerts`,
/// `/calendar?view=week&mode=agenda`), read alike by the phone's hub and the
/// desk.
abstract final class CalendarAddressWords {
  static const view = 'view';
  static const mode = 'mode';
  static const member = 'member';

  /// The Alerts view (where `/events` lands), as a view or a desk mode.
  static const alerts = 'alerts';

  /// The desk's dated feed, the phone's Agenda.
  static const agenda = 'agenda';

  /// The desk's one-day view.
  static const day = 'day';
}

/// What the address asks the phone's hub to show: its Alerts view, or one
/// of its views ([view] null keeps the one on screen).
typedef HubAddressView = ({bool alerts, CalendarView? view});

/// #3065, #4848 — the view [query] names for the phone's hub, at any width;
/// null when it names none. The desk's addresses read too: its Agenda mode
/// is the Agenda, and its one-day view — which a phone has not — is the
/// Month view, whose feed is the one selected day.
HubAddressView? hubViewOfAddress(Map<String, String> query) {
  final view = query[CalendarAddressWords.view];
  final mode = query[CalendarAddressWords.mode];
  if (view == CalendarAddressWords.alerts || mode == CalendarAddressWords.alerts) {
    return (alerts: true, view: null);
  }
  if (mode == CalendarAddressWords.agenda) return (alerts: false, view: CalendarView.agenda);
  if (view == CalendarAddressWords.day) return (alerts: false, view: CalendarView.month);
  final named = CalendarView.values.asNameMap()[view];
  return named == null ? null : (alerts: false, view: named);
}

/// #4069 — the member `/calendar?member=ID` names (a member's "All
/// bookings"); null when it names none.
String? memberOfAddress(Map<String, String> query) {
  final id = query[CalendarAddressWords.member];
  return id == null || id.isEmpty ? null : id;
}

/// Calls [on] with what [read] finds in the address, now and each time a
/// later address finds something else; returns how to stop listening. The
/// hub sits in the shell's indexed stack, so it is told rather than rebuilt:
/// an address changed while it stays built (#4848) is followed too.
VoidCallback listenForAddressed<T extends Object>(
  BuildContext context,
  T? Function(Map<String, String> query) read,
  void Function(T found) on,
) {
  final router = GoRouter.maybeOf(context);
  if (router == null) return () {};
  T? last;
  void take() {
    final found = read(router.routeInformationProvider.value.uri.queryParameters);
    if (found != null && found != last) on(found);
    last = found;
  }

  take();
  router.routeInformationProvider.addListener(take);
  return () => router.routeInformationProvider.removeListener(take);
}
