// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4051 -- the task walks (docs/testing/task-walks.md), each one driven through the real routed app from its own Demo
// link, to the state its participant must read back. A walk whose link, state or read-back drifts fails here before a
// person is asked to walk it. What no test shows -- whether someone who has never seen the app finds the way -- stays
// with the walks themselves.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';

/// Opens the walk's link at a desk window: the Demo, its space, its persona and its screen.
Future<ProviderContainer> _open(WidgetTester tester, {required DemoPersona persona, required String to}) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start(persona: persona);
  addTearDown(journey.dispose);
  journey.root
      .read(pendingDemoLinkProvider.notifier)
      .hold(DemoLink.parse({'space': 'pezenas', 'persona': persona.name, 'to': to}));
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await _settle(tester);
  return ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
}

/// A page and its transition, in bounded frames.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

String _path(ProviderContainer c) => c.read(routerProvider).routeInformationProvider.value.uri.path;

void main() {
  testWidgets('walk 1: Chiara owes two late invoices; U-2026-04-01 is its total less her payment, late since 8 May', (
    tester,
  ) async {
    final container = await _open(tester, persona: DemoPersona.owner, to: '/invoices');
    expect(_path(container), '/invoices');

    // The invoicing home lists who owes: Chiara, with what she owes in all.
    final chiara = find.byKey(const ValueKey('records-row-member-3-EUR'));
    expect(find.descendant(of: chiara, matching: find.text('€153.28')), findsOneWidget);
    await tester.tap(chiara);
    await _settle(tester);
    expect(_path(container), '/invoices/customer/member-3');

    // Her record: two invoices still open, each with its due date and how late it is.
    final record = find.byKey(const ValueKey('list-detail-record-customer:member-3'));
    for (final text in ['U-2026-04-01', '€113.28', '5 days late', 'U-2026-04-04', '€40.00', '6 days late']) {
      expect(
        find.descendant(of: record, matching: find.text(text)),
        findsOneWidget,
        reason: text,
      );
    }

    // The invoice: what is open, of which total, due when.
    await tester.tap(find.descendant(of: record, matching: find.text('U-2026-04-01')));
    await _settle(tester);
    final summary = find.byKey(const ValueKey('invoice-page-summary'));
    expect(summary, findsOneWidget);
    expect(find.descendant(of: summary, matching: find.text('€113.28')), findsOneWidget);
    expect(find.descendant(of: summary, matching: find.text('open of €226.55 · due 8 May')), findsOneWidget);
  });
}
