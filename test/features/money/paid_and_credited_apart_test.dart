// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An invoice of 120.00 with a credit note of 20.00 and a payment of 30.00: 70.00 is due, and no figure of the customer
// counts more; what was paid and what was credited are two amounts with two names.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_lines.dart';
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/domain/customer_statement.dart';
import 'package:deskilo/features/money/presentation/invoicing/customer_page.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page_parts.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _today = DateTime(2026, 11, 10);

/// The invoice of 120.00, of which [paid] was paid and [credited] given back by a credit note, due on [due].
Receivable _invoice({int paid = 3000, int credited = 2000, DateTime? due}) => Receivable(
  invoiceId: 'i',
  customerId: 'c',
  customerName: 'SASU Exemple',
  number: '2026-0063',
  currency: 'EUR',
  totalMinor: 12000,
  openMinor: 12000 - paid - credited,
  paidMinor: paid,
  creditedMinor: credited,
  issuedOn: DateTime(2026, 9, 7),
  dueOn: due ?? DateTime(2026, 9, 21),
  stage: paid > 0 ? ReceivableStage.partlyPaid : ReceivableStage.open,
);

/// What the server answers for it: the invoice without what was paid, and the credit note beside it.
final _statement = CustomerStatement(
  memberId: 'c',
  asOf: _today,
  currencies: statementCurrencies(
    lines: const {
      'EUR': [
        StatementLine(
          invoiceId: 'i',
          number: '2026-0063',
          totalCents: 12000,
          stillDueCents: 9000,
          state: StatementLineState.partlyPaid,
        ),
        StatementLine(
          invoiceId: 'n',
          number: '2026-0064',
          totalCents: 2000,
          stillDueCents: -2000,
          state: StatementLineState.creditNote,
        ),
      ],
    },
    credits: const {},
  ),
);

/// The document the invoice's page reads its heading from.
final _document = Invoice(
  id: 'i',
  workspaceId: 'w',
  memberId: 'c',
  number: '2026-0063',
  issuedAt: DateTime.utc(2026, 9, 7),
  title: 'September',
  lines: const [InvoiceLine(label: 'Desk', amountCents: 12000)],
  totalCents: 12000,
  currency: 'EUR',
  memberName: 'SASU Exemple',
  memberAddress: '',
  workspaceName: 'W',
  workspaceAddress: '',
  issuerName: 'O',
  signature: '',
);

/// Shows the customer's page with the invoice.
Future<void> _customer(WidgetTester tester) async {
  await pumpApp(
    tester,
    CustomerPage(
      customerId: 'c',
      receivables: [_invoice()],
      today: _today,
      mode: ReminderMode.byHand,
      statement: _statement,
      onOpenInvoice: (_) {},
      onAction: (_) {},
    ),
    overrides: standardTestOverrides(),
  );
  await tester.pumpAndSettle();
}

/// The line under the amount of the invoice's page for [receivable].
Future<String> _settled(WidgetTester tester, Receivable receivable) async {
  await pumpApp(
    tester,
    SingleChildScrollView(child: InvoiceSummaryCard(invoice: _document, receivable: receivable, today: _today)),
    overrides: standardTestOverrides(),
  );
  await tester.pumpAndSettle();
  return tester.widget<Text>(find.byKey(const ValueKey('invoice-page-part-settled'))).data!;
}

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  testWidgets('debt, late and not yet due add up where a credit note took a part', (tester) async {
    await _customer(tester);
    final card = find.byKey(const ValueKey('customer-page-owed'));
    expect(tester.widget<Text>(find.byKey(const ValueKey('customer-page-owed-EUR'))).data, '€70.00');
    expect(find.descendant(of: card, matching: find.text('€70.00')), findsNWidgets(2));
    expect(find.descendant(of: card, matching: find.text('€90.00')), findsNothing);
  });

  testWidgets('the invoice page names what was paid and what was credited apart', (tester) async {
    expect(await _settled(tester, _invoice()), '€30.00 paid, €20.00 credited, €70.00 still owed');
  });

  testWidgets('only paid, or only credited, is named alone', (tester) async {
    expect(await _settled(tester, _invoice(credited: 0)), '€30.00 paid, €90.00 still owed');
    expect(await _settled(tester, _invoice(paid: 0)), '€20.00 credited, €100.00 still owed');
  });

  group('the line of a payment in the activity', () {
    /// The line of a payment of [paid] on an invoice that still owed [due], in the language [code].
    String line(int paid, int? due, {String code = 'en', String? resolution}) => eventLine(
      lookupAppLocalizations(Locale(code)),
      WorkspaceEvent(
        id: 'e',
        workspaceId: 'w',
        type: EventType.invoicePayment,
        action: EventAction.created,
        actorMemberId: 'c',
        subjectMemberId: 'c',
        payload: {
          'number': '2026-0063',
          'amount_cents': paid,
          'paid_cents': paid,
          'due_cents': ?due,
          'resolution': ?resolution,
        },
        status: EventStatus.applied,
        createdAt: DateTime.utc(2026, 11, 10),
      ),
      const {},
      const {},
      MoneyFormat('EUR', locale: 'en'),
      format: const AppFormat(locale: 'en', currencyCode: 'EUR'),
    );

    test('a part payment says it is one and what is left', () {
      expect(line(3000, 10000), 'Part payment of €30.00 for invoice 2026-0063, €70.00 left to pay');
      expect(line(3000, 10000, code: 'fr'), startsWith('Paiement partiel de €30.00 pour la facture 2026-0063, reste €70.00'));
    });

    test('what pays the whole or more than it is the payment of the invoice', () {
      const whole = 'Invoice 2026-0063 paid — €100.00';
      expect(line(10000, 10000), whole);
      expect(line(10000, 9000), whole);
    });

    test('a credit note paid back in a part is no part payment of an invoice', () {
      expect(line(3000, 10000, resolution: 'refunded'), 'Invoice 2026-0063 paid — €30.00');
    });

    test('where the event does not say what was due, nothing is said of a rest', () {
      expect(line(10000, null), 'Invoice 2026-0063 paid — €100.00');
    });
  });
}
