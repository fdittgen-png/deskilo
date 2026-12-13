// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4959 -- the issuers' register and the invoicing overview with an invoice whose payment was matched under a
// resolution this app does not know (a newer wire value): its amount is said, never shown as 0; the overview counts it
// apart and says its amounts leave it out; read again under a known resolution, it is what it always was.
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/application/receivables_answers.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_list.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_summary_strip.dart';
import 'package:deskilo/features/money/presentation/invoicing/receivables_adapter.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/read_probe.dart';

final _en = AppLocalizationsEn();
final _late = DateTime(2026, 10, 15, 12);
DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

Invoice _invoice(String id, int totalCents) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'INV-$id',
  issuedAt: DateTime(2026, 7, 31),
  title: '2026-07',
  period: '2026-07',
  lines: const [],
  totalCents: totalCents,
  currency: 'EUR',
  memberName: 'Ana Martin',
  memberAddress: '',
  workspaceName: 'Test Space',
  workspaceAddress: '',
  issuerName: 'Flo',
  signature: 'sig',
);

InvoiceMatch _match(String resolution) => InvoiceMatch(
  invoiceId: 'i',
  paidCents: 3000,
  resolution: resolution,
  matchedAt: DateTime(2026, 8, 10),
);

List<Receivable> _read(
  Map<String, InvoiceMatch> matches,
  List<Invoice> invoices,
) => ReceivablesReader(
  matches: matches,
  reminders: const {},
  rules: const DunningRules(),
  now: _late,
  dayOf: _day,
).read(invoices);

void main() {
  final invoice = _invoice('i', 10000);
  final other = _invoice('j', 2000);

  test('a newer wire value: the row says its amount is unknown and owes nothing collectable', () {
    final r = _read({'i': _match('over_split_future')}, [invoice]).single;
    expect(r.amountUnknown, isTrue);
    expect(r.openMinor, 0);
    expect(r.reminderDueLevel, isNull);
  });

  test('the overview counts it apart from the amounts', () {
    final owed = owedOf(
      _read({'i': _match('over_split_future')}, [invoice, other]),
      _day(_late),
    );
    expect(owed.single.unknown, 1);
    expect(
      owed.single.totalMinor,
      2000,
      reason: 'no remainder of €70 is invented',
    );
  });

  test('read again under a known resolution, nothing is unknown and the remainder counts once', () {
    final rows = _read({'i': _match('under_accepted')}, [invoice, other]);
    expect(rows.any((r) => r.amountUnknown), isFalse);
    final owed = owedOf(rows, _day(_late));
    expect((owed.single.unknown, owed.single.totalMinor), (0, 7000 + 2000));
  });

  Future<void> pumpStrip(WidgetTester tester, List<OwedInCurrency> owed) =>
      pumpStateScreen(
        tester,
        Scaffold(
          body: InvoicingSummaryStrip(
            owed: owed,
            toDo: 0,
            filter: InvoicingFilter.open,
            onFilter: (_) {},
            toDoCard: const SizedBox.shrink(),
            monthFigures: const [],
          ),
        ),
        overrides: standardTestOverrides(),
        size: const Size(1024, 800),
      );

  testWidgets('the strip says what its amounts leave out', (tester) async {
    await pumpStrip(
      tester,
      owedOf(
        _read({'i': _match('over_split_future')}, [invoice, other]),
        _day(_late),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text(_en.invoicingAwaitingVerification(1)), findsOneWidget);
  });

  testWidgets('and nothing when every amount is known', (tester) async {
    await pumpStrip(
      tester,
      owedOf(
        _read({'i': _match('under_accepted')}, [invoice, other]),
        _day(_late),
      ),
    );
    expect(
      find.byKey(const ValueKey('invoicing-summary-unverified')),
      findsNothing,
    );
  });
}
