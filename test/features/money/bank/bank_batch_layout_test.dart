// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The list of sure matches before they are confirmed, on every width and with
// large text: every row can be read and pressed, the total and both buttons
// stay inside the window.

import 'package:deskilo/features/money/domain/bank/bank_match.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_batch_dialog.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Three movements, each naming its invoice for what it owes, with long names.
final List<BankWorkItem> _batch = BankWorkList(
  [
    for (var i = 1; i <= 3; i++)
      StoredBankLine(
        id: 'l$i',
        position: i,
        bookingDate: DateTime.utc(2026, 2, i),
        valueDate: DateTime.utc(2026, 2, i),
        amountCents: 123400 + i,
        currency: 'EUR',
        remittance: 'Invoice 2026-000$i',
        status: BankLineStatus.open,
      ),
  ],
  [
    for (var i = 1; i <= 3; i++)
      OpenInvoice(
        id: 'i$i',
        number: '2026-000$i',
        memberName: 'Atelier de menuiserie Montagnac et associés $i',
        currency: 'EUR',
        issuedAt: DateTime.utc(2026, 1, 20),
        dueCents: 123400 + i,
      ),
  ],
  windowDays: 30,
).items;

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('three sure matches at ${width.toInt()}, text ${scale.toInt()}x', (tester) async {
        tester.view
          ..physicalSize = Size(width, 844)
          ..devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final sent = <String>[];
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showBankBatchDialog(
                      context,
                      _batch,
                      send: (batch) async {
                        sent.addAll([for (final item in batch) item.line.id]);
                        return [for (final item in batch) (item: item, status: BankLineStatus.matched, error: null)];
                      },
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final window = Offset.zero & Size(width, 844);
        for (final key in ['bank-batch-cancel', 'bank-batch-confirm']) {
          final button = tester.getRect(find.byKey(ValueKey(key)));
          expect(window.expandToInclude(button), window, reason: '$key is inside the window');
          expect(button.height, greaterThanOrEqualTo(48));
        }
        expect(find.textContaining('Confirm the 3 sure matches'), findsOneWidget);

        // the last row is reached and taken out of the press
        final last = find.byKey(const ValueKey('bank-batch-line-l3'));
        await tester.scrollUntilVisible(last, 80, scrollable: find.byType(Scrollable).last);
        await tester.ensureVisible(last);
        await tester.pumpAndSettle();
        final list = tester.getRect(find.byType(ListView));
        expect(list.height, greaterThanOrEqualTo(280), reason: 'room to read the list');
        expect(find.descendant(of: last, matching: find.textContaining('2026-0003')), findsOneWidget);
        expect(tester.getSize(last).height, greaterThanOrEqualTo(48));
        await tester.tap(last);
        await tester.pumpAndSettle();
        expect(find.textContaining('Confirm the 2 sure matches'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('bank-batch-confirm')));
        await tester.pumpAndSettle();
        expect(sent, ['l1', 'l2']);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
