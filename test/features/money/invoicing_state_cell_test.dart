// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A state in the invoice table is one pill on one line, never cut; what goes
// with it (the reminder) is a word in a column of its own, the first to go
// where the room is short, and then the row's menu says it. At the list's
// minimum width, in the five languages, "5 days late" is whole, read from the
// painted line, not by a width guess. The row keeps the height of one line,
// all of it opens the invoice, and the phone list keeps its one chip with
// both in it.
import 'package:deskilo/core/i18n/capitalize.dart';
import 'package:deskilo/core/ui/kit/records_table_parts.dart';
import 'package:deskilo/core/ui/kit/status_chip.dart';
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_home.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_home_screen.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/figures_whole.dart';
import '../../helpers/mouse.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

final _today = DateTime(2026, 5, 13);

/// Five days late, reminder 1 sent: the Demo's longest state.
final _late = Receivable(
  invoiceId: 'inv-1',
  customerId: 'c-1',
  customerName: 'Bruno Kessler',
  number: 'F-2026-0402',
  currency: 'EUR',
  totalMinor: 10080,
  openMinor: 10080,
  issuedOn: DateTime(2026, 4, 24),
  dueOn: DateTime(2026, 5, 8),
  stage: ReceivableStage.open,
  remindersSent: 1,
);

Future<List<String>> _opened(
  WidgetTester tester, {
  required Locale locale,
  required bool wide,
  double width = kInvoicingListMinWidth,
}) async {
  final opened = <String>[];
  await pumpApp(
    tester,
    Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: InvoicingHome(
            wide: wide,
            data: InvoicingHomeData(
              receivables: [_late],
              today: _today,
              month: 'May',
              currency: 'EUR',
              mode: ReminderMode.byHand,
            ),
            actions: InvoicingHomeActions(
              onOpenInvoice: opened.add,
              onOpenCustomer: (_) {},
              onCustomerAction: (_, _) {},
              onTodo: (_) {},
              onRetry: (_) {},
              onNewInvoice: () {},
            ),
          ),
        ),
      ),
    ),
    locale: locale,
    size: const Size(1600, 3000),
  );
  await tester.pumpAndSettle();
  final l = lookupAppLocalizations(locale);
  // The invoices view, not the customers'.
  await tester.tap(
    find.descendant(
      of: find.byKey(const ValueKey('invoicing-view')),
      matching: find.text(l.featureInvoicing),
    ),
  );
  await tester.pumpAndSettle();
  return opened;
}

void main() {
  // the table measures its values: in the app's font, as at a desk
  setUpAll(loadRealFonts);

  for (final code in ['en', 'fr', 'de', 'es', 'it']) {
    testWidgets('at the list\'s minimum width the state is one pill on one line, and the reminder is a word of its own '
        '($code)', (tester) async {
      final l = lookupAppLocalizations(Locale(code));
      await _opened(tester, locale: Locale(code), wide: true);
      final row = find.byKey(const ValueKey('records-row-inv-1'));
      final pill = find.descendant(of: row, matching: find.byType(StatusChip));
      expect(tester.widget<StatusChip>(pill).label, l.invoicingDaysLate(5));
      expect(figureProblems(tester, pill), isEmpty);

      // the reminder has its column where there is room, and is said in the row's menu where there is none
      final reminder = find.text(capitalizeFirst(l.invoicingReminderLevelSent(1), locale: code));
      if (reminder.evaluate().isEmpty) {
        await tester.longPress(row);
        await tester.pumpAndSettle();
      }
      expect(reminder, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('with room the reminder stands beside the state, and the row keeps the height of one line', (tester) async {
    await connectMouse(tester);
    final opened = await _opened(tester, locale: const Locale('de'), wide: true, width: 1400);
    final row = find.byKey(const ValueKey('records-row-inv-1'));
    final reminder = find.byKey(const ValueKey('invoicing-state-detail-inv-1'));
    expect(tester.widget<Text>(reminder).data, 'Mahnung 1 gesendet');
    expect(tester.getRect(row).height, recordRowHeight);
    await tester.tap(reminder);
    await tester.pumpAndSettle();
    expect(opened, ['inv-1']);
  });

  testWidgets('the phone list is unchanged: one chip with the whole state', (
    tester,
  ) async {
    final l = lookupAppLocalizations(const Locale('en'));
    await _opened(tester, locale: const Locale('en'), wide: false, width: 390);
    expect(find.byKey(const ValueKey('invoicing-state-inv-1')), findsNothing);
    final chip = tester.widget<StatusChip>(
      find.descendant(
        of: find.byKey(const ValueKey('invoicing-row-inv-1')),
        matching: find.byType(StatusChip),
      ),
    );
    expect(chip.label, l.invoicingStatusReminderSent(5, 1));
    expect(chip.whole, isFalse);
  });
}
