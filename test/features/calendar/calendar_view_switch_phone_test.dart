// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4848 — at 390 px the calendar's view switch names the view on screen in
// whole words (a segmented button gives each segment the same width, so a
// label in one segment was cut to "Ag…"), in every language; and the address
// names the phone's view, the desk's included.
import 'package:deskilo/core/ui/calendar/calendar_view.dart';
import 'package:deskilo/core/ui/calendar/calendar_view_bar.dart';
import 'package:deskilo/features/calendar/providers/calendar_view_request.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

const _switch = ValueKey('calendar-view-switch');

/// Every text of the switch row that was cut.
List<String> _cut(WidgetTester tester) => [
  for (final e in find
      .descendant(of: find.byType(CalendarViewBar), matching: find.byType(RichText))
      .evaluate())
    if ((e.renderObject! as RenderParagraph).didExceedMaxLines) (e.widget as RichText).text.toPlainText(),
];

void main() {
  for (final language in ['en', 'de', 'fr', 'es', 'it']) {
    testWidgets('$language at 390: each view is named whole', (tester) async {
      final l10n = lookupAppLocalizations(Locale(language));
      final views = <(String, CalendarView, bool)>[
        (l10n.calendarViewAgenda, CalendarView.agenda, false),
        (l10n.calendarViewWeek, CalendarView.week, false),
        (l10n.reserveMonthView, CalendarView.month, false),
        (l10n.calendarViewAlerts, CalendarView.agenda, true),
      ];
      for (final (name, view, alerts) in views) {
        await pumpApp(
          tester,
          Scaffold(
            body: CalendarViewBar(
              view: view,
              onView: (_) {},
              onToday: () {},
              alertsAvailable: true,
              alertsSelected: alerts,
              onAlerts: () {},
              alertsCount: 2,
            ),
          ),
          locale: Locale(language),
          size: const Size(390, 844),
        );
        expect(_cut(tester), isEmpty, reason: '$language $name');
        expect(
          find.descendant(of: find.byType(CalendarViewBar), matching: find.text(name)),
          findsOneWidget,
          reason: 'the view on screen says its whole name: $name',
        );
        expect(tester.getRect(find.byKey(_switch)).right, lessThanOrEqualTo(390));
      }
    });
  }

  test('the address names the phone\'s view, the desk\'s too', () {
    expect(hubViewOfAddress(const {'view': 'alerts'}), (alerts: true, view: null));
    expect(hubViewOfAddress(const {'view': 'week', 'mode': 'alerts'}), (alerts: true, view: null));
    expect(hubViewOfAddress(const {'view': 'week', 'mode': 'agenda'}), (alerts: false, view: CalendarView.agenda));
    expect(hubViewOfAddress(const {'view': 'week'}), (alerts: false, view: CalendarView.week));
    expect(hubViewOfAddress(const {'view': 'month'}), (alerts: false, view: CalendarView.month));
    expect(hubViewOfAddress(const {'view': 'agenda'}), (alerts: false, view: CalendarView.agenda));
    // A phone has no one-day view: the Month view's feed is the one day.
    expect(hubViewOfAddress(const {'view': 'day'}), (alerts: false, view: CalendarView.month));
    expect(hubViewOfAddress(const {}), isNull);
    expect(hubViewOfAddress(const {'view': 'nonsense'}), isNull);
    expect(memberOfAddress(const {'member': ''}), isNull);
    expect(memberOfAddress(const {'member': 'm1'}), 'm1');
  });
}
