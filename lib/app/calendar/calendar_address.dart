// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the business's calendar shows, as an address: /calendar?board=places&view=week&day=2026-11-12&res=BOOKING. A
// reload, a link and the way back open the same days. Words of older links are read too.
import 'package:flutter/foundation.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import '../../core/ui/board/board_preferences.dart' show boardPeriodWords;
import '../../features/calendar/providers/calendar_view_request.dart' show CalendarAddressWords, memberOfAddress;

/// What the calendar holds, one tab each.
enum CalendarTab {
  /// The person's own dates, or those of a member they may look at.
  mine,

  /// Every place and who has it.
  places,

  /// The classes, for who plans them.
  sessions,

  /// What waits for a decision, and what happened.
  alerts,
}

@immutable
class CalendarAddress {
  const CalendarAddress({this.tab, this.day, this.period, this.form, this.rows, this.bookingId, this.memberId});

  static const _path = '/calendar', _board = 'board', _day = 'day', _rows = 'cols', _booking = 'res';

  static const _forms = {
    'times': BoardForm.times,
    'resources': BoardForm.resources,
    'list': BoardForm.list,
    // links from before the calendar had one page
    'table': BoardForm.list,
    CalendarAddressWords.agenda: BoardForm.list,
  };

  /// Null where the address leaves a choice to the page.
  final CalendarTab? tab;
  final Day? day;
  final BoardPeriod? period;
  final BoardForm? form;

  /// What the rows of the classes stand for: the rooms, the teachers or the projects.
  final String? rows;

  /// The booking open beside the places.
  final String? bookingId;

  /// The member the calendar opens on, from their "All bookings".
  final String? memberId;

  factory CalendarAddress.parse(Map<String, String> query) {
    final view = query[CalendarAddressWords.view], mode = query[CalendarAddressWords.mode], rows = query[_rows];
    final agenda = mode == CalendarAddressWords.agenda || view == CalendarAddressWords.agenda;
    final booking = switch (query[_booking]) {
      final id? when id.isNotEmpty => id,
      _ => null,
    };
    return CalendarAddress(
      tab: view == CalendarAddressWords.alerts || mode == CalendarAddressWords.alerts
          ? CalendarTab.alerts
          : CalendarTab.values.asNameMap()[query[_board]] ??
                (booking != null || mode == 'table'
                    ? CalendarTab.places
                    : mode == CalendarAddressWords.agenda
                    ? CalendarTab.mine
                    : null),
      day: Day.tryParse(query[_day]),
      // the agenda of an older link meant the days ahead, not one of them
      period: boardPeriodWords[view] ?? (agenda ? BoardPeriod.month : null),
      form: _forms[mode] ?? _forms[view] ?? (rows == null ? null : BoardForm.resources),
      rows: rows,
      bookingId: booking,
      memberId: memberOfAddress(query),
    );
  }

  /// The address as a location of the app.
  String get location {
    final query = {
      _board: ?tab?.name,
      CalendarAddressWords.view: ?boardPeriodWords.keys.where((word) => boardPeriodWords[word] == period).firstOrNull,
      _day: ?day?.iso,
      CalendarAddressWords.mode: ?form?.name,
      _rows: ?(form == BoardForm.resources ? rows : null),
      _booking: ?bookingId,
      CalendarAddressWords.member: ?memberId,
    };
    return Uri(path: _path, queryParameters: query.isEmpty ? null : query).toString();
  }
}
