// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4766 / #3680 -- a message's reference reads money's records through the
// NoteMoneyRecords contract. A read that fails reaches the person as the
// failure, with Try again, never as an empty answer; with money not wired the
// reference opens nothing and fails nothing.
import 'package:deskilo/core/navigation/note_money_records.dart';
import 'package:deskilo/features/workspace/domain/member_note_refs.dart';
import 'package:deskilo/features/workspace/presentation/widgets/note_record_open.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

/// Money's records whose first invoice read fails, and which then open.
class _FailsOnce implements NoteMoneyRecords {
  int failures = 1;
  final List<String> opened = [];

  @override
  Future<List<NoteInvoice>> invoices(WidgetRef ref) async => const [];

  @override
  Future<List<LedgerEntry>> myLedger(WidgetRef ref) async => const [];

  @override
  Future<void> openInvoice(BuildContext context, WidgetRef ref, String id) async {
    if (failures > 0) {
      failures--;
      throw StateError('the invoices could not be read');
    }
    opened.add(id);
  }

  @override
  void openPaymentMonth(BuildContext context, WidgetRef ref, String period) {}
}

Future<void> _pump(WidgetTester tester, List<Override> overrides) => tester.pumpWidget(
  ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Consumer(
          builder: (context, ref, _) => Center(
            child: ElevatedButton(
              onPressed: () => openRecordById(context, ref, kind: NoteRecordKind.invoice, id: 'inv-1'),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  testWidgets('a failed invoice read says so with Try again, and Try again opens it', (tester) async {
    final money = _FailsOnce();
    await _pump(tester, [noteMoneyRecordsProvider.overrideWithValue(money)]);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining(en.readStateFailed), findsOneWidget);
    expect(money.opened, isEmpty);

    await tester.tap(find.text(en.commonRetry));
    await tester.pumpAndSettle();
    expect(money.opened, ['inv-1']);
  });

  testWidgets('with money not wired, a reference opens nothing and fails nothing', (tester) async {
    await _pump(tester, const []);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining(en.readStateFailed), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
