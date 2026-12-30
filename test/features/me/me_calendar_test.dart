// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1 -- the person's own calendar: a week of dates from two businesses and an invoice another business sent;
// narrowed by business and by group; a date of a business the person belongs to opens that business, a document
// received opens as received; a read that fails is said with Try again, and the retry reads it; the entry is there
// only when the installation offers the calendar; the pages are read in turn, and a kind nobody knows stays unknown.
// On the phone a day, at the desk a week, and the keys move the period. A date tapped is looked at in the peek, which
// opens it.
import 'package:deskilo/core/shortcuts/app_shortcuts.dart';
import 'package:deskilo/core/shortcuts/shortcut_scope.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/me/presentation/me_calendar_entry.dart';
import 'package:deskilo/features/me/presentation/me_calendar_screen.dart';
import 'package:deskilo/features/me/providers/me_calendar_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/board_finders.dart';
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
      clockProvider.overrideWithValue(FixedClock(_now)), realClockProvider.overrideWithValue(FixedClock(_now)),
      meCalendarRepositoryProvider.overrideWithValue(calendar),
    ],
  );
  await tester.pumpAndSettle();
  return (calendar: calendar, opened: opened, router: router);
}

Finder _entry(MeCalendarItem i) => boardEntry(i.title);

/// Looks at [i] in the peek and opens it from there.
Future<void> _open(WidgetTester tester, MeCalendarItem i) async {
  await press(tester, _entry(i).first);
  await press(tester, find.byKey(const ValueKey('me-calendar-peek-open')));
}

void main() {
  for (final size in [_phone, _desk]) {
    testWidgets('a past Yoga class opens its own details at $size', (tester) async {
      final yoga = _item('yoga-1', MeCalendarKind.attendedClass, 'ws-1', 'Studio',
          _now.subtract(const Duration(hours: 1)), title: 'Yoga');
      final result = await _pump(tester, items: [yoga], size: size);
      await tester.tap(_entry(yoga).first);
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
      await tester.tap(_entry(taught).first);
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
      expect(_entry(i), findsOneWidget, reason: i.title);
      expect(boardEntryWords(tester, i.title), contains(i.business));
    }
    expect(boardEntryWords(tester, 'Workshop preparation'), allOf(contains('KC-2026-0003'), contains('108.00')));
  });

  testWidgets('narrowed by business, then by group', (tester) async {
    await _pump(tester);
    // #4921 -- each business is a chip in its own hue.
    await tester.ensureVisible(find.byKey(const ValueKey('me-calendar-business-ws-10')));
    await press(tester, find.byKey(const ValueKey('me-calendar-business-ws-10')));
    expect(_entry(_items[2]), findsOneWidget);
    expect(_entry(_items[0]), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('me-calendar-group-bookings')));
    await tester.tap(find.byKey(const ValueKey('me-calendar-group-bookings')));
    await tester.pump();
    expect(_entry(_items[2]), findsNothing, reason: 'an invoice is not a booking');
  });

  testWidgets('a date of a business the person belongs to opens it; a document received opens as received', (tester) async {
    final (:opened, calendar: _, router: _) = await _pump(tester);
    await _open(tester, _items[1]);
    expect(opened, ['ws-2']);
    await _open(tester, _items[2]);
    expect(find.text('received ws-10'), findsOneWidget);
  });

  testWidgets('a read that fails is said, and Try again reads it', (tester) async {
    final pumped = await _pump(tester, fail: Exception('offline'));
    expect(_entry(_items[0]), findsNothing);
    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('inline-banner-action')));
    expect(pumped.calendar.asked, hasLength(2), reason: 'read again');
    expect(_entry(_items[0]), findsOneWidget);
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

  testWidgets('at the desk: a week, narrowed by business and by group; the keys and the tools move it', (tester) async {
    final pumped = await _pump(tester, size: _desk);
    expect((pumped.calendar.asked.last.from, pumped.calendar.asked.last.to), (DateTime(2026, 5, 10), DateTime(2026, 5, 17)));
    await press(tester, find.byKey(const ValueKey('me-calendar-business-ws-10')));
    expect((_entry(_items[2]).evaluate().length, _entry(_items[0]).evaluate().length), (1, 0));
    await tester.tap(find.byKey(const ValueKey('me-calendar-business-all')));
    await press(tester, find.byKey(const ValueKey('me-calendar-group-bookings')));
    expect((_entry(_items[2]).evaluate().length, _entry(_items[0]).evaluate().length), (0, 1));
    final keys = tester.widget<ShortcutScope>(find.byType(ShortcutScope)).handlers;
    keys[AppShortcutId.nextPeriod]!();
    await tester.pumpAndSettle();
    expect(pumped.calendar.asked.last.from, DateTime(2026, 5, 17), reason: 'the next week');
    await press(tester, find.text('Month'));
    expect(pumped.calendar.asked.last.from, DateTime(2026, 4, 26), reason: 'a month in whole weeks');
    keys[AppShortcutId.today]!();
    await tester.pumpAndSettle();
    expect(_entry(_items[0]), findsWidgets);
  });
}
