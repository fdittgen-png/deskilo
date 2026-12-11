// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4916 -- /billing lists each place's own price, read from its plan, so every
// charge of an invoice can be checked there. Through the real routed Demo app,
// at the desk (1440 x 900) and on a phone (390 x 844):
//   * each charge of the newcomers' invoices (Studio Nord's meeting-room half
//     days, Farid's 5-day pack) is a row of /billing that names it at its price;
//   * the place's row is read-only and links to the plan where it is changed.
import 'package:deskilo/core/demo/seed/demo_newcomers_seed.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/features/money/presentation/widgets/billing_place_prices.dart';
import 'package:deskilo/features/plan/domain/floor_plan.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/domain/office.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/screens/demo_journeys.dart' show pumpDemo;

/// Bounded pumps: a page that never settles fails on what it shows.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

GoRouter _router(WidgetTester tester) => GoRouter.of(tester.element(find.byType(Scaffold).first));

Future<void> _go(WidgetTester tester, String location) async {
  _router(tester).go(location);
  await _settle(tester);
}

/// A row of /billing: a place's price, a package's table row or its card.
final _rows = find.byWidgetPredicate((w) {
  final key = w.key;
  if (key is! ValueKey<String>) return false;
  final k = key.value;
  return (k.startsWith('billing-place-') && !k.startsWith('billing-place-edit-') && k != 'billing-place-prices') ||
      k.startsWith('records-row-') ||
      k.startsWith('records-card-');
});

/// The texts of each row of /billing.
List<List<String>> _rowTexts(WidgetTester tester) => [
  for (final row in _rows.evaluate())
    [
      for (final e
          in find.descendant(of: find.byElementPredicate((x) => x == row), matching: find.byType(Text)).evaluate())
        (e.widget as Text).data ?? '',
    ],
];

String _euros(int cents) => '€${cents ~/ 100}.${(cents % 100).toString().padLeft(2, '0')}';

Future<void> _walkInvoices(WidgetTester tester, Size size) async {
  final journey = await pumpDemo(tester, openHub: false, size: size);
  final money = journey.fixture.money;
  final newcomers = {demoStudioNord, demoFaridHaddad};
  final months = {
    for (final e in money.ledger)
      if (newcomers.contains(e.memberId)) (e.memberId, e.period),
  };
  // The charges each newcomer's month-close invoice carries (invoice_lines_for).
  final charges = [
    for (final (member, period) in months)
      for (final line in money.derivedLines(member, period))
        if (line.amountCents > 0) line,
  ];
  expect(charges.map((l) => l.label), containsAll(['Meeting room, half day', demoReleasedPack.name]));

  await _go(tester, '/billing');
  expect(tester.takeException(), isNull, reason: 'the page lays out at ${size.width} px');
  expect(find.byKey(const ValueKey('billing-section-place-prices')), findsOneWidget);
  final rows = _rowTexts(tester);
  for (final c in charges) {
    expect(
      rows.where((r) => r.contains(c.label) && r.any((t) => t.contains(_euros(c.amountCents)))),
      isNotEmpty,
      reason: '"${c.label}" ${_euros(c.amountCents)}: a tariff /billing shows at that price (rows: $rows)',
    );
  }
}

void main() {
  testWidgets('every charge of the newcomers\' invoices is a tariff /billing shows, at the desk', (tester) async {
    await _walkInvoices(tester, const Size(1440, 900));
  });

  testWidgets('every charge of the newcomers\' invoices is a tariff /billing shows, on a phone', (tester) async {
    await _walkInvoices(tester, const Size(390, 844));
  });

  testWidgets('a place\'s price is read-only and links to its plan', (tester) async {
    await pumpDemo(tester, openHub: false, size: const Size(1440, 900));
    await _go(tester, '/billing');
    final row = find.byKey(const ValueKey('billing-place-office-${DemoSpace.meetingRoom}'));
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.byType(TextField)),
      findsNothing,
      reason: 'the price is changed on the plan, never here',
    );
    final edit = find.byKey(const ValueKey('billing-place-edit-office-${DemoSpace.meetingRoom}'));
    await tester.ensureVisible(edit);
    await tester.tap(edit);
    await _settle(tester);
    expect(_router(tester).routeInformationProvider.value.uri.path, '/editor/level/${DemoSpace.firstFloor}');
  });

  test('only a place booked as a whole with a price is listed, level first', () {
    const level = Level(
      id: 'l1',
      workspaceId: 'ws',
      name: 'Ground',
      sortOrder: 0,
      bookableAsWhole: true,
      priceCents: 9000,
    );
    Office office(String id, {required bool whole, required int cents}) => Office(
      id: id,
      workspaceId: 'ws',
      levelId: 'l1',
      name: id,
      color: 0,
      bookableAsWhole: whole,
      priceCents: cents,
      rect: const GridRect(x: 0, y: 0, w: 1, h: 1),
    );
    final plan = FloorPlan(
      levelId: 'l1',
      desks: const [],
      seats: const [],
      offices: [
        office('priced', whole: true, cents: demoMeetingRoomHalfDayCents),
        office('free', whole: true, cents: 0),
        office('seats', whole: false, cents: 500),
      ],
    );
    expect(
      [
        for (final t in placeTariffs({level: plan})) (t.key, t.halfDayCents, t.editAt),
      ],
      [('level-l1', 9000, '/editor'), ('office-priced', demoMeetingRoomHalfDayCents, '/editor/level/l1')],
    );
  });
}
