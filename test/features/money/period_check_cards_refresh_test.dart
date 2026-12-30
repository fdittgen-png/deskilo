// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The month's check beside the bank: card sales that wait for the bank are
// named; once a movement paid them, or gave them back, a page that shows the
// answer shows the new one, at once or when the person comes back to it. A
// page that was never asked asks for nothing.
import 'dart:async';

import 'package:deskilo/app/business_day_wiring.dart';
import 'package:deskilo/app/realtime_invalidations.dart' show invalidationFor;
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart';
import 'package:deskilo/core/realtime/saved_to.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/period_check.dart';
import 'package:deskilo/features/money/presentation/widgets/period_check_panel.dart';
import 'package:deskilo/features/money/providers/period_check_providers.dart';
import 'package:deskilo/features/workspace/domain/site.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import 'period_check_answers.dart';

/// Answers what the bank has not paid at the moment it is asked.
class _Books implements PeriodCheckReader {
  /// Whether the card sales of the weekend still wait.
  bool waits = true;
  int asked = 0;

  @override
  Future<PeriodCheck> read(String workspaceId, String issuerSiteId, DateTime from, DateTime to) async {
    asked++;
    return PeriodCheck.fromJson({
      ...periodAnswer(),
      'state': waits ? 'differences' : 'clean',
      'digest': 'waits $waits',
      'postings': waits
          ? differentPart([
              {
                'reason': 'till_cards_unpaid', 'day': '2026-05-09', 'last_day': '2026-05-10', 'count': 2, 'days': 10,
                'total_cents': 73000, 'currency': 'EUR',
              },
            ])
          : cleanPart(),
    });
  }
}

void main() {
  final unpaid = find.textContaining('730.00');

  /// The accounting page with the check, over [books].
  Future<void> open(WidgetTester tester, _Books books) async {
    await pumpApp(
      tester,
      const Scaffold(body: SingleChildScrollView(child: PeriodCheckPanel(workspaceId: 'ws-1'))),
      size: const Size(390, 2400),
      locale: const Locale('en'),
      overrides: [
        clockProvider.overrideWithValue(FixedClock(DateTime(2026, 6, 2, 10))),
        realClockProvider.overrideWithValue(FixedClock(DateTime(2026, 6, 2, 10))),
        enabledFeatureKeysProvider.overrideWithValue(const {accountingBookKey}),
        myPermissionsProvider.overrideWithValue(const {WorkspacePermission.viewFinances}),
        sitesProvider.overrideWith((ref) async => const [Site(id: 's1', workspaceId: 'ws-1', name: 'Shop', isDefault: true)]),
        periodCheckReaderProvider.overrideWithValue(books),
        invalidationLookupProvider.overrideWithValue(invalidationFor),
      ],
    );
    await tester.pump();
  }

  /// What the bank page does after it saved: it names the table of the movements.
  Future<void> bankSaved(WidgetTester tester) async {
    var done = false;
    unawaited(
      savedTo(
        tester.element(find.byType(PeriodCheckPanel, skipOffstage: false)) as WidgetRef,
        const ['bank_statement_lines'],
      ).then((_) => done = true),
    );
    await tester.pumpAndSettle();
    expect(done, isTrue, reason: 'the bank page does not wait for the check');
  }

  testWidgets('a payout matched, then taken back: the open check follows both times', (tester) async {
    final books = _Books();
    await open(tester, books);
    await tester.tap(find.byKey(const ValueKey('period-check-run')));
    await tester.pumpAndSettle();
    expect(unpaid, findsWidgets);

    books.waits = false;
    await bankSaved(tester);
    expect(unpaid, findsNothing);
    expect(find.byKey(const ValueKey('period-check-changed')), findsOneWidget);

    books.waits = true;
    await bankSaved(tester);
    expect(unpaid, findsWidgets);
    expect(books.asked, 3);
  });

  testWidgets('matched on a page opened over the check: the new state stands there on the way back', (tester) async {
    final books = _Books();
    await open(tester, books);
    await tester.tap(find.byKey(const ValueKey('period-check-run')));
    await tester.pumpAndSettle();
    final navigator = Navigator.of(tester.element(find.byType(PeriodCheckPanel)));
    navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('bank')))).ignore();
    await tester.pumpAndSettle();
    books.waits = false;
    await bankSaved(tester);
    await bankSaved(tester);
    expect(books.asked, 1, reason: 'nobody looks at the check');
    navigator.pop();
    await tester.pumpAndSettle();
    expect(unpaid, findsNothing);
    expect(books.asked, 2);
  });

  testWidgets('a check nobody asked for is not run by the bank', (tester) async {
    final books = _Books();
    await open(tester, books);
    await bankSaved(tester);
    expect(books.asked, 0);
  });
}
