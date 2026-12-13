// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1 -- the person's own calendar: a week of dates from two businesses and an invoice another business sent;
// narrowed by business and by group; a date of a business the person belongs to opens that business, a document
// received opens as received; a read that fails is said with Try again, and the retry reads it; the entry is there
// only when the installation offers the calendar; the pages are read in turn, and a kind nobody knows stays unknown.
// At the desk: the week across the monitor, a date picked shows what it is beside it and opens from there, the
// businesses narrow it, and the keys move the period.
import 'package:deskilo/core/shortcuts/app_shortcuts.dart';
import 'package:deskilo/core/shortcuts/shortcut_scope.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/me/presentation/desk/me_calendar_desk_grid.dart';
import 'package:deskilo/features/me/presentation/kit/me_tokens.dart';
import 'package:deskilo/features/me/presentation/me_calendar_entry.dart';
import 'package:deskilo/features/me/presentation/me_calendar_screen.dart';
import 'package:deskilo/features/me/providers/me_calendar_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/pump_app.dart';

/// A phone held upright, and a desktop window.
const _phone = Size(420, 1400);
const _desk = Size(1440, 900);

/// Wednesday 13 May 2026, 08:00.
final _now = DateTime(2026, 5, 13, 8);

MeCalendarItem _item(String id, MeCalendarKind kind, String ws, String business, DateTime at,
        {bool member = true, String title = '', int? amount, String? number}) =>
    MeCalendarItem(
      kind: kind,
      id: id,
      businessId: ws,
      business: business,
      member: member,
      at: at,
      title: title,
      amountMinor: amount,
      currency: amount == null ? null : 'EUR',
      number: number,
      key: '${kind.wire}:$id',
    );

final _items = [
  _item('b1', MeCalendarKind.booking, 'ws-1', 'Atelier du Marché', DateTime(2026, 5, 13, 9), title: 'Desk 4'),
  _item('b2', MeCalendarKind.booking, 'ws-2', 'Limmat Cowork Zurich', DateTime(2026, 5, 13, 14), title: 'Seat A2'),
  _item('i1', MeCalendarKind.invoice, 'ws-10', 'Kessler Conseil', DateTime(2026, 5, 13, 10),
      member: false, title: 'Workshop preparation', amount: 10800, number: 'KC-2026-0003'),
];

class _Calendar implements MeCalendarRepository {
  _Calendar(this.items);

  final List<MeCalendarItem> items;
  Object? failNext;
  final asked = <({DateTime from, DateTime to, MeCalendarCursor? after})>[];

  @override
  Future<MeCalendarPage> page(DateTime from, DateTime to, {MeCalendarCursor? after, int limit = 200}) async {
    asked.add((from: from, to: to, after: after));
    if (failNext case final e?) {
      failNext = null;
      throw e as Exception;
    }
    final rest = [for (final i in items) if (after == null || i.key.compareTo(after.key) > 0) i];
    if (rest.length <= limit) return MeCalendarPage(rest);
    final page = rest.take(limit).toList();
    return MeCalendarPage(page, next: (at: page.last.at, key: page.last.key));
  }
}

Future<({_Calendar calendar, List<String> opened, GoRouter router})> _pump(WidgetTester tester,
    {List<MeCalendarItem>? items, Object? fail, Size size = _phone, List<String>? records}) async {
  final calendar = _Calendar(items ?? _items)..failNext = fail;
  final opened = <String>[];
  final router = GoRouter(
    initialLocation: '/me/calendar',
    routes: [
      GoRoute(
        path: '/me/calendar',
        builder: (_, _) => MeCalendarScreen(
          openBusiness: (_, _, id) async => opened.add(id),
          // #4921 S9 -- a record opened by its kind and id, only where a test asks for it
          openRecord: records == null ? null : (_, _, item) async => records.add(item.id),
        ),
      ),
      GoRoute(path: '/account-activity', builder: (_, state) => Text('received ${state.uri.queryParameters['workspace']}')),
    ],
  );
  await pumpApp(
    tester,
    null,
    router: router,
    size: size,
    overrides: [
      clockProvider.overrideWithValue(FixedClock(_now)),
      meCalendarRepositoryProvider.overrideWithValue(calendar),
    ],
  );
  await tester.pumpAndSettle();
  return (calendar: calendar, opened: opened, router: router);
}

Finder _row(MeCalendarItem i) => find.byKey(ValueKey('me-calendar-item-${i.key}'));
Finder _chip(MeCalendarItem i) => find.byKey(ValueKey('me-calendar-desk-item-${i.key}'));

void main() {
  for (final size in [_phone, _desk]) {
    testWidgets('a past Yoga class opens its own details at $size', (tester) async {
      final yoga = _item('yoga-1', MeCalendarKind.attendedClass, 'ws-1', 'Studio',
          _now.subtract(const Duration(hours: 1)), title: 'Yoga');
      final result = await _pump(tester, items: [yoga], size: size);
      await tester.tap(size == _desk ? _chip(yoga).first : _row(yoga));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      // #4921 S9 -- in Me's peek, with its place; a class taken has no roster to open
      final peek = find.byKey(const ValueKey('me-calendar-peek'));
      expect(find.descendant(of: peek, matching: find.text('Yoga')), findsOneWidget);
      expect(find.descendant(of: peek, matching: find.text('Studio')), findsOneWidget);
      expect(find.byKey(const ValueKey('me-calendar-peek-roster')), findsNothing);
      expect(result.opened, isEmpty);
      await tester.tap(find.byKey(const ValueKey('me-calendar-peek-close')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(peek, findsNothing);
    });

    testWidgets('a session taught opens in the peek, and its one action is the roster, at $size', (tester) async {
      final taught = _item('session-7', MeCalendarKind.teaching, 'ws-1', 'Studio',
          _now.subtract(const Duration(hours: 2)), title: 'Pilates');
      final records = <String>[];
      await _pump(tester, items: [taught], size: size, records: records);
      await tester.tap(size == _desk ? _chip(taught).first : _row(taught));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const ValueKey('me-calendar-peek-roster')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(records, ['session-7']);
      expect(find.byKey(const ValueKey('me-calendar-peek')), findsNothing);
    });
  }

  testWidgets('the day shows its dates from each business, an invoice received with its number and amount', (tester) async {
    await _pump(tester);
    for (final i in _items) {
      expect(_row(i), findsOneWidget, reason: i.title);
    }
    expect(find.descendant(of: _row(_items[2]), matching: find.textContaining('KC-2026-0003')), findsOneWidget);
    expect(find.descendant(of: _row(_items[2]), matching: find.textContaining('108.00')), findsOneWidget);
    expect(find.descendant(of: _row(_items[1]), matching: find.textContaining('Limmat Cowork Zurich')), findsOneWidget);
  });

  testWidgets('narrowed by business, then by group', (tester) async {
    await _pump(tester);
    // #4921 -- each business is a chip in its own hue.
    await tester.ensureVisible(find.byKey(const ValueKey('me-calendar-business-ws-10')));
    await tester.tap(find.byKey(const ValueKey('me-calendar-business-ws-10')));
    await tester.pumpAndSettle();
    expect(_row(_items[2]), findsOneWidget);
    expect(_row(_items[0]), findsNothing);
    await tester.tap(find.byKey(const ValueKey('me-calendar-group-bookings')));
    await tester.pump();
    expect(_row(_items[2]), findsNothing, reason: 'an invoice is not a booking');
    expect(find.byKey(const ValueKey('me-calendar-empty')), findsOneWidget);
  });

  testWidgets('a date of a business the person belongs to opens it; a document received opens as received', (tester) async {
    final (:opened, calendar: _, router: _) = await _pump(tester);
    await tester.tap(_row(_items[1]));
    await tester.pumpAndSettle();
    expect(opened, ['ws-2']);
    await tester.tap(_row(_items[2]));
    await tester.pumpAndSettle();
    expect(find.text('received ws-10'), findsOneWidget);
  });

  testWidgets('a read that fails is said, and Try again reads it', (tester) async {
    final pumped = await _pump(tester, fail: Exception('offline'));
    expect(_row(_items[0]), findsNothing);
    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('inline-banner-action')));
    await tester.pumpAndSettle();
    expect(pumped.calendar.asked, hasLength(2), reason: 'read again');
    expect(_row(_items[0]), findsOneWidget);
  });

  testWidgets('the entry is there only when the installation offers the calendar', (tester) async {
    for (final on in [false, true]) {
      await pumpApp(
        tester,
        const Material(child: MeCalendarEntry(entryKey: 'me-calendar')),
        overrides: [meCalendarEnabledProvider.overrideWithValue(on)],
      );
      expect(find.byKey(const ValueKey('me-calendar')), on ? findsOneWidget : findsNothing);
    }
  });

  test('the pages are read in turn, and a kind nobody knows stays unknown', () async {
    final many = [
      for (var n = 0; n < 450; n++)
        _item('x${n.toString().padLeft(3, '0')}', MeCalendarKind.booking, 'ws-1', 'A', DateTime(2026, 5, 13, 9)),
    ];
    final calendar = _Calendar(many);
    final read = await readMeCalendar(calendar, DateTime(2026, 5, 11), DateTime(2026, 5, 18));
    expect(read, hasLength(450));
    expect(calendar.asked, hasLength(3), reason: 'two full pages, then the last');
    expect(MeCalendarKind.of('gathering'), MeCalendarKind.unknown);
    expect(MeCalendarKind.of('invoice_due'), MeCalendarKind.invoiceDue);
    expect(MeCalendarKind.invoiceDue.received, isTrue);
  });

  testWidgets('at the desk: the week across the monitor; a date picked is shown beside it and opens from there', (tester) async {
    final (:opened, calendar: _, router: _) = await _pump(tester, size: _desk);
    expect(find.byKey(const ValueKey('me-calendar-desk')), findsOneWidget);
    for (final i in _items) {
      expect(_chip(i), findsWidgets, reason: i.title);
    }
    await tester.tap(_chip(_items[2]).first);
    await tester.pump();
    final pane = find.byKey(ValueKey('me-calendar-date-pane-${_items[2].key}'));
    expect(find.descendant(of: pane, matching: find.textContaining('KC-2026-0003')), findsOneWidget);
    expect(find.descendant(of: pane, matching: find.text('Kessler Conseil')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('me-calendar-date-back')));
    await tester.pump();
    expect(find.byKey(const ValueKey('me-calendar-day-pane')), findsOneWidget);
    await tester.tap(_chip(_items[1]).first);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('me-calendar-date-open')));
    await tester.pumpAndSettle();
    expect(opened, ['ws-2']);
  });

  testWidgets('at the desk: a business narrows the calendar, a group too; the keys move the period', (tester) async {
    final pumped = await _pump(tester, size: _desk);
    await tester.tap(find.byKey(const ValueKey('me-calendar-business-ws-10')));
    await tester.pump();
    expect(_chip(_items[2]), findsWidgets);
    expect(_chip(_items[0]), findsNothing);
    await tester.tap(find.byKey(const ValueKey('me-calendar-group-bookings')));
    await tester.pump();
    expect(_chip(_items[2]), findsNothing, reason: 'an invoice is not a booking');
    await tester.tap(find.byKey(const ValueKey('me-calendar-business-all')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('me-calendar-group-bookings')));
    await tester.pump();
    expect(_chip(_items[0]), findsWidgets);
    expect(
      tester.widget<ShortcutScope>(find.byType(ShortcutScope)).handlers.keys,
      containsAll([AppShortcutId.today, AppShortcutId.previousPeriod, AppShortcutId.nextPeriod]),
    );
    // #4921 -- a business keeps one hue wherever it is drawn, whatever order its dates come in.
    final t = MeTokens.of(tester.element(find.byKey(const ValueKey('me-calendar-desk'))));
    await tester.tap(find.byKey(const ValueKey('me-calendar-business-all')));
    await tester.pump();
    final chip = tester.widget<MeCalendarChip>(find.ancestor(of: _chip(_items[0]).first, matching: find.byType(MeCalendarChip)));
    expect(chip.color, t.sourceHueOf(_items[0].businessId));
    // the month picker moves the calendar to the day picked in it
    expect(find.byKey(const ValueKey('me-calendar-go-to-date')), findsOneWidget);
    final week = pumped.calendar.asked.last.from;
    await tester.tap(find.byKey(const ValueKey('me-calendar-next')));
    await tester.pumpAndSettle();
    expect(pumped.calendar.asked.last.from, DateTime(week.year, week.month, week.day + 7), reason: 'the next week');
    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();
    expect(pumped.calendar.asked.last.from, DateTime(2026, 5));
  });

  // #4921 -- at the desk, a day picked on the month moves the calendar to its week.
  testWidgets('at the desk: Go to date moves the calendar to the day picked', (tester) async {
    final pumped = await _pump(tester, size: _desk);
    final before = pumped.calendar.asked.last.from;
    // typed, as a person at a keyboard goes to a day
    await tester.enterText(
      find.descendant(of: find.byKey(const ValueKey('me-calendar-go-to-date')), matching: find.byType(TextField)),
      '6/15/2026',
    );
    await tester.pump();
    final after = pumped.calendar.asked.last.from;
    expect(after.isAfter(before), isTrue);
    expect(after.month, 6, reason: 'the week of June 15');
  });
}
