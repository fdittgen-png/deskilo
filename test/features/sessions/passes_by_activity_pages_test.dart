// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A studio with yoga beside languages, where its passes are kept, sold and bought: each stands under the activity it is
// for, one for both under a heading of its own, one for everything last, on a phone and on a desktop. Without activities,
// and when the categories could not be read, the list is the one it was, with nothing said about it.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/sessions/domain/session_desk_customers.dart';
import 'package:deskilo/features/sessions/presentation/class_unpaid_booking.dart';
import 'package:deskilo/features/sessions/presentation/session_sell_pass_sheet.dart';
import 'package:deskilo/features/sessions/providers/class_directory_provider.dart';
import 'package:deskilo/features/sessions/providers/session_product_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/board_finders.dart';
import 'activity_words_kit.dart';

const _ws = 'ws-1';

/// A pass of ten called [name], limited to the categories [limits].
SessionProduct _pass(String name, Set<String> limits) => SessionProduct(
  id: name,
  kind: SessionProductKind.sessionPass,
  name: name,
  priceMinor: 6000,
  currency: 'EUR',
  sessions: 10,
  validityDays: 180,
  categoryIds: limits,
);

/// By name, as the business reads them: the pass for both, the one for everything, the languages, the yoga.
final _passes = [
  _pass('Both ten', {'c-yoga', 'c-lang'}),
  _pass('Every ten', const {}),
  _pass('French ten', {'c-lang'}),
  _pass('Morning ten', {'c-yoga'}),
];

/// Offers every pass for a class nobody has paid.
class _Shop implements ClassDirectory {
  const _Shop();

  @override
  Future<ClassBuyOffer> offer(String workspace, String session) async => ClassBuyOffer(
    seller: 'Studio',
    cancelHours: 12,
    holdMinutes: 30,
    products: [
      for (final p in _passes) ClassPassOption(id: p.id, name: p.name, priceMinor: p.priceMinor, currency: p.currency),
    ],
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The page on which the business keeps its passes; the catalogue that may stand in its place is off.
Future<void> _keeps(WidgetTester tester, double width, CategoryRead read, {List<SessionProduct>? passes}) =>
    pumpActivities(
      tester,
      width,
      read,
      '/sessions/products',
      without: {WorkspaceFeature.useCatalogue},
      products: InMemorySessionProducts(products: {_ws: passes ?? _passes}),
    );

/// The sheet that sells a pass to a client, its choice open.
Future<void> _sells(WidgetTester tester, double width, CategoryRead read) async {
  await pumpActivities(
    tester,
    width,
    read,
    '/sessions/appointment',
    products: InMemorySessionProducts(products: {_ws: _passes}),
  );
  unawaited(
    showSellPassSheet(
      activityPage(tester).$1,
      workspaceId: _ws,
      customer: const DeskCustomer(memberId: 'm-1', name: 'Camille', holdings: []),
    ),
  );
  await tester.pumpAndSettle();
  await press(tester, find.byKey(const ValueKey('desk-task-sell-choice')));
}

/// The dialog that buys a pass, reached as a member reaches it: a class was refused for want of one.
Future<void> _buys(WidgetTester tester, double width, CategoryRead read) async {
  await pumpActivities(
    tester,
    width,
    read,
    '/sessions/appointment',
    products: InMemorySessionProducts(products: {_ws: _passes}),
    overrides: [classDirectoryProvider.overrideWith((ref, _) => const _Shop())],
  );
  final (context, ref) = activityPage(tester);
  unawaited(
    UnpaidBooking(context, ref, workspaceId: _ws, session: activityClass(activityServices.first)).say(
      const PostgrestException(message: 'nothing pays for it', code: DkCode.dko03),
    ),
  );
  await tester.pumpAndSettle();
  await press(tester, find.byKey(const ValueKey('session-buy-place')));
}

/// The headings, from the top of the page to its end.
const _headings = ['Yoga', 'Languages', 'Several activities', 'All activities'];

/// Where the line saying [text] stands; the last one, where a closed field says it too.
double _top(WidgetTester tester, Finder text) => tester.getTopLeft(text.last).dy;

void main() {
  for (final width in [390.0, 1440.0]) {
    for (final (place, open) in [
      ('the page that keeps them', _keeps),
      ('the sheet that sells one', _sells),
      ('the dialog that buys one', _buys),
    ]) {
      testWidgets('at ${width.round()}, $place: the passes stand under their activity', (tester) async {
        await open(tester, width, CategoryRead.activities);
        final tops = <double>[];
        for (final (heading, pass) in const [
          ('Yoga', 'Morning ten'),
          ('Languages', 'French ten'),
          ('Several activities', 'Both ten'),
          ('All activities', 'Every ten'),
        ]) {
          expect(find.text(heading), findsOneWidget);
          expect(tester.getSemantics(find.text(heading)).flagsCollection.isHeader, isTrue, reason: 'read as a heading');
          tops
            ..add(_top(tester, find.text(heading)))
            ..add(_top(tester, find.textContaining(pass)));
        }
        expect(tops, [...tops]..sort(), reason: 'each heading over its own passes, in the order of the activities');
        expect(tester.takeException(), isNull);
      });

      for (final read in [CategoryRead.plain, CategoryRead.failed]) {
        testWidgets('at ${width.round()}, $place, categories ${read.name}: the list as it was', (tester) async {
          await open(tester, width, read);
          for (final heading in _headings) {
            expect(find.text(heading), findsNothing);
          }
          final tops = [for (final p in _passes) _top(tester, find.textContaining(p.name))];
          expect(tops, [...tops]..sort());
          expect(find.text('Retry'), findsNothing, reason: 'headings are nothing to say an error about');
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('at ${width.round()} a heading goes with the last pass under it', (tester) async {
      await _keeps(tester, width, CategoryRead.activities);
      final archive = find.byKey(const ValueKey('session-product-archive-French ten'));
      await Scrollable.ensureVisible(tester.element(archive), alignment: 0.5);
      await tester.pumpAndSettle();
      await press(tester, archive);
      expect(find.text('Languages'), findsNothing);
      expect(find.text('Yoga'), findsOneWidget);
      expect(find.textContaining('French ten'), findsOneWidget, reason: 'kept among the archived');
    });

    testWidgets('at ${width.round()} passes of one activity alone need no heading', (tester) async {
      await _keeps(tester, width, CategoryRead.activities, passes: [_passes.last]);
      expect(find.text('Morning ten'), findsOneWidget);
      expect(find.text('Yoga'), findsNothing);
    });
  }
}
