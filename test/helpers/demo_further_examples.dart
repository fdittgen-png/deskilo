// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One of the further examples of the Demo's entry, opened as a visitor opens it, shows the record it names. The page is the
// one of its task, in the business and as the person of its link; and its words say the person, the item or the document
// that stands first in the line under the title, with the state that line gives it. An example that names only a kind
// shows a row of that kind. Where the record is one tap further, behind the button of the title or among the details, that
// tap is made.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_recovery.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../ux/experience_guards.dart' show loadRealFonts;
import 'demo_journey.dart';
import 'demo_page_orders.dart' show demoWordsShown;

/// What the page of an example says of its record: words that stand together, in this order.
typedef _Said = List<String>;

/// The name that stands first in the line under the title of [example].
String _firstNamed(DemoRecovery example) => example.context.split(' · ').first;

/// The record of [example] as its page says it. An example added to the entry page is added here, with its record.
_Said _recordOf(DemoRecovery example) {
  final named = _firstNamed(example);
  return switch ((
    example.link.workspaceId,
    example.link.to,
    example.link.record,
  )) {
    (demoFirstSpaceId, _, DemoRecord.instalment) => [named, 'already settled'],
    (demoFirstSpaceId, _, DemoRecord.receipt) => [
      named,
      'Ordered',
      'Received',
      'Rejected',
      '4 kg',
    ],
    (demoFirstSpaceId, _, DemoRecord.dispatch) => [
      'Mugs',
      '8 of 20 left to deliver',
    ],
    (demoFirstSpaceId, _, DemoRecord.supplierBill) => [
      named,
      'billed before 0 kg',
    ],
    (demoFirstSpaceId, _, DemoRecord.uncertainInvoice) => ['outcome unknown'],
    (demoFirstSpaceId, _, DemoRecord.twoRecords) => [
      'Join with another record',
    ],
    (demoFirstSpaceId, _, DemoRecord.missedClass) => [named, 'Did not come'],
    (demoFirstSpaceId, '/money/quotes', _) => [named, 'Declined'],
    (demoFirstSpaceId, '/money/orders', _) => [named, 'Cancelled'],
    (demoFirstSpaceId, '/money/space-rental', _) => [named],
    (demoFirstSpaceId, '/events', _) => [
      '$named (€100.80) could not be checked at Mollie',
    ],
    (demoFirstSpaceId, '/money/accounting', _) => ['Bank lines to match', '23'],
    (demoFirstSpaceId, '/money/purchases/approvals', _) => [
      named,
      'Telecom service',
      '€58.80',
    ],
    (demoFirstSpaceId, '/stock/cycle-counts', _) => [
      'High-value shelf',
      'still to count',
    ],
    (demoFirstSpaceId, '/stock/reorder', _) => [
      'Low stock',
      'Coffee beans',
      'reorder point',
    ],
    (demoFirstSpaceId, '/till/receipts', _) => [
      'Sale R-00001',
      'Oat milk',
      'Coffee beans',
    ],
    (demoFirstSpaceId, '/till/drawer', _) => ['Front counter', 'Open the till'],
    (demoFirstSpaceId, '/sessions/book', _) => [named, 'On the waiting list'],
    (demoStudioSpaceId, '/sessions/timetable', _) => [named, 'Studio A'],
    (demoPracticeSpaceId, '/invoices', _) => [
      'Bruno Kessler',
      'reminder 1 sent',
    ],
    (demoFreelancerSpaceId, '/money/quotes', _) => [
      'Domaine des Aires',
      'Accepted',
    ],
    (demoShopSpaceId, '/stock/expiry', _) => ['Oat milk', 'MILK-09'],
    _ => throw StateError('the example "${example.task}" has no record here'),
  };
}

/// Whether [words] stand close together among [shown], in their order; names are compared without their capitals, which an
/// address gives a surname.
bool _together(List<String> shown, _Said words) {
  const near = 8;
  for (var at = 0; at < shown.length; at++) {
    var next = 0;
    for (final said in shown.skip(at).take(near)) {
      while (next < words.length &&
          said.toLowerCase().contains(words[next].toLowerCase())) {
        next++;
      }
    }
    if (next == words.length) return true;
  }
  return false;
}

/// A fixed number of frames: the Demo keeps timers and streams alive.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the page of [example] as far as its record goes, where the record is one tap further.
Future<void> _reach(WidgetTester tester, DemoRecovery example) async {
  final taps = switch ((example.link.to, example.link.record)) {
    (_, DemoRecord.uncertainInvoice) => [
      find.byKey(const ValueKey('invoice-page-details')),
    ],
    ('/money/space-rental', _) => [
      find.text(example.task).last,
      find.byKey(const ValueKey('space-rent-out-place')),
    ],
    _ => const <Finder>[],
  };
  for (final tap in taps) {
    await tester.ensureVisible(tap);
    await _frames(tester);
    await tester.tap(tap);
    await _frames(tester);
  }
}

/// Whether [example] opens in the first business on a page of its sales, its purchases or its accounts.
bool demoOpensOnMoney(DemoRecovery example) =>
    example.link.workspaceId == demoFirstSpaceId &&
    (example.link.to!.startsWith('/money') ||
        example.link.to!.startsWith('/invoices'));

/// Declares one test for each of the further examples [isHere] takes. The letters are the app's own: a list leaves out
/// the columns that do not fit, and the square letters of a test are twice as wide.
void demoFurtherExamples(bool Function(DemoRecovery example) isHere) {
  setUpAll(loadRealFonts);
  for (final example in demoRecoveryCases(AppLocalizationsEn()).where(isHere)) {
    testWidgets('${example.task}: ${example.context}', (tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final link = example.link;
      final journey = DemoJourney.start(persona: link.persona!);
      addTearDown(journey.dispose);
      journey.root.read(pendingDemoLinkProvider.notifier).hold(link);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: journey.root,
          child: const DeskiloRoot(),
        ),
      );
      await demoOpened(tester);
      final app = ProviderScope.containerOf(
        tester.element(find.byType(DeskiloApp)),
      );
      final at = app
          .read(routerProvider)
          .routerDelegate
          .currentConfiguration
          .uri;
      expect(app.read(currentWorkspaceProvider).value?.id, link.workspaceId);
      // the alerts of a business stand in its calendar
      if (link.to != '/events') {
        expect(
          at.path,
          startsWith(link.to!),
          reason: 'its own page, not the one the business starts on',
        );
      }

      await _reach(tester, example);
      final shown = demoWordsShown();
      expect(
        _together(shown, _recordOf(example)),
        isTrue,
        reason: '${_recordOf(example)} at $at: $shown',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }
}
