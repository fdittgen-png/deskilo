// The monthly bill of a member: what prints without an own design, and what prints with one.
// Copy to test/features/money/, then: flutter test test/features/money/zz_probe_bill_test.dart
import 'package:deskilo/features/money/domain/bill_pdf.dart';
import 'package:deskilo/features/money/domain/bill_sections.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_data_letters.dart';
import 'package:deskilo/features/money/domain/report_facts.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo_document_model/report_blocks.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

const period = '2026-07';
const strings = BillPdfStrings(
  title: 'Monthly bill', subscription: 'Subscription 50%', entitlement: '24 of 22 half-days used', overage: '2 extra half-days',
  accessorySupplements: 'Accessory supplements', services: 'Consumed services', servicesTotal: 'Services total', serviceFallback: 'Service',
  packages: 'Day packages', openPositions: 'Open positions', pendingBadge: 'pending validation', paymentsCredits: 'Payments & credits',
  paymentFallback: 'Payment', expenseFallback: 'Expense', adjustmentFallback: 'Adjustment', eventPayment: 'Payment', eventExpense: 'Expense',
  eventAdjustment: 'Adjustment', balance: 'Balance', settled: 'Settled', outstanding: 'Outstanding');

LedgerEntry entry(String id, LedgerKind kind, LedgerCategory category, int cents, String what) => LedgerEntry(
  id: id, memberId: 'm', kind: kind, category: category, amountCents: cents, description: what, period: period, createdAt: DateTime.utc(2026, 7, 5));

String said(List<ReportBlock> blocks) => [
  for (final b in blocks) switch (b) { ReportTableRow(:final cells) => cells.join(' | '), ReportText(:final text) || ReportSubheading(:final text) || ReportMuted(:final text) => text, _ => null },
].whereType<String>().join('\n           ');

void main() => test('I8', () async {
  await initializeDateFormatting('en');
  // subscription 150.00, two services 9.00 together, a day package 40.00, one payment 150.00
  const statement = Statement(period: period, subscriptionPct: 50, feeCents: 15000, includedHalfDays: 22, openDays: 22, usedHalfDays: 22,
      extraHalfDays: 0, overageCents: 0, creditsCents: 15000 - 900 - 4000, balanceCents: -4900);
  final sections = buildBillSections(period: period, memberId: 'm', nowPeriod: period, pendingEvents: const [], ledger: [
    entry('1', LedgerKind.charge, LedgerCategory.service, 500, 'Coffee'),
    entry('2', LedgerKind.charge, LedgerCategory.service, 400, 'Printing'),
    entry('3', LedgerKind.charge, LedgerCategory.package, 4000, 'Five days'),
    entry('4', LedgerKind.credit, LedgerCategory.payment, 15000, 'Transfer'),
  ]);
  final bill = buildBillReport(BillDocument(statement: statement, sections: sections, currencyCode: 'EUR', workspaceName: 'Space',
      memberName: 'Member', periodLabel: 'July', strings: strings, locale: 'en'));
  final data = statementReportData(const ReportStrings(),
      const StatementFacts(statement: statement, workspaceName: 'Space', memberName: 'Member', periodLabel: 'July', currencyCode: 'EUR'),
      reference: const TaxReferenceSet([]));
  final own = renderReportBands(bands: const ReportBands(header: '# {{ workspace }}', body: '{% for line in lines %}{{ line.label }} | {{ line.amount }}\n{% endfor %}= Balance | {{ total }}'), data: data)!;
  print('without an own design:\n           ${said(bill.body)}\n');
  print('with an own design (its lines are the shipped ones of the statement):\n           ${said(own.body)}\n');
  final lost = [for (final w in ['Coffee', 'Printing', 'Five days', 'Transfer']) if (said(bill.body).contains(w) && !said(own.body).contains(w)) w];
  print('${lost.length == 4 ? 'HOLDS ' : 'FALSE '} I8  the first own design of the statement loses the services, packages and payments of the bill: $lost');
  final paid = RegExp(r'101[.,]00').hasMatch(said(own.body)) && !said(own.body).contains('150.00 |');
  print('${paid ? 'HOLDS ' : 'FALSE '} I8  the same print says 101.00 were paid, and the member paid 150.00');
});
