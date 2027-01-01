// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: a period holds an invoice by its day, and days are counted on the calendar of the business. A period begins on
// a day, which has no zone; the invoice has a moment. Compared with each other, the first or the last invoice of a year
// falls into the year of the device. The same holds for the days a reminder counts and for the day an invoice is due.
import 'package:deskilo/core/time/business_day.dart';
import 'package:deskilo/core/time/calendar_days.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/generic_journal_export.dart';
import 'package:deskilo/features/money/application/journal_completeness.dart';
import 'package:deskilo/features/money/application/jurisdiction/register_context_builder.dart';
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo/features/money/domain/business_receivables.dart';
import 'package:deskilo/features/money/domain/customer_statement.dart';
import 'package:deskilo/features/money/domain/customer_statement_report.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/domain/finance_invoice.dart';
import 'package:deskilo/features/money/domain/posting_rules.dart';
import 'package:deskilo/features/money/domain/recapitulative_statement.dart';
import 'package:deskilo/features/money/domain/report_data_letters.dart';
import 'package:deskilo/features/money/domain/report_facts.dart';
import 'package:deskilo/features/money/domain/vat_register_it.dart';
import 'package:deskilo/features/money/presentation/accounting_export_till_sales.dart';
import 'package:deskilo/features/money/presentation/invoicing/receivables_adapter.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';
import 'package:deskilo_jurisdiction_es/deskilo_jurisdiction_es.dart' show registerDocuments;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/invoice_day_files.dart';

/// The reverse-charged amount a list of sales to other countries takes.
const _reverseCharged = InvoiceVatTotal(percent: 0, category: 'AE', grossCents: 1200, netCents: 1200, vatCents: 0);

PostingBook _book() {
  BookAccount account(String code, AccountType type) => BookAccount(
    id: 'acc-$code', workspaceId: 'ws', issuerSiteId: 'site', code: code, name: code, type: type,
    isPosting: true, origin: AccountOrigin.manual, revision: 1,
  );
  BookMapping mapping(BookRole role, String code, DateTime from) => BookMapping(
    id: '${role.wire}-$code', workspaceId: 'ws', issuerSiteId: 'site', role: role, accountId: 'acc-$code',
    effectiveFrom: from, revision: 1,
  );
  return PostingBook(
    accounts: [
      account('411000', AccountType.asset),
      account('706026', AccountType.income),
      account('706027', AccountType.income),
      account('445710', AccountType.liability),
    ],
    mappings: [
      mapping(BookRole.customers, '411000', DateTime(2020)),
      // the account the sales go to changes with the year
      mapping(BookRole.revenue, '706026', DateTime(2020)),
      mapping(BookRole.revenue, '706027', DateTime(2027)),
      mapping(BookRole.vatOutput, '445710', DateTime(2020)),
    ],
    issuerSiteId: 'site',
  );
}

/// What the business in [zone] is still owed on [invoice] at [now], as the page Invoices reads it.
({DateTime dueOn, int daysLate}) _onPage(Invoice invoice, String zone, DateTime now, {DunningRules rules = DunningRules.defaults}) {
  DateTime dayOf(DateTime at) => businessDateOf(at, zone);
  final row = ReceivablesReader(matches: const {}, reminders: const {}, rules: rules, now: now, dayOf: dayOf).read([invoice]).single;
  return (dueOn: row.dueOn!, daysLate: -row.daysToDue(dayOf(now))!);
}

void main() {
  setUpAll(initializeDateFormatting);

  for (final c in invoiceDayCases) {
    group('issued in ${c.zone} on ${c.day}', () {
      final invoice = invoiceOfDayCase(c);
      final year = int.parse(c.day.substring(0, 4)), other = year == 2026 ? 2027 : 2026;

      /// The years of [read] that hold the invoice: the one of its day and no other.
      void onlyItsYear(bool Function(DateTime from, DateTime to) read) => expect(
        (read(DateTime(year), DateTime(year + 1)), read(DateTime(other), DateTime(other + 1))),
        (true, false),
      );

      test('the register of the Italian return', () {
        onlyItsYear((from, to) => registeredInvoices([invoice], from: from, to: to).isNotEmpty);
      });

      test('the Spanish registers', () {
        final documents = registerDocumentsOf([invoice], const []);
        onlyItsYear((from, to) => registerDocuments(documents, from: from, to: to).isNotEmpty);
      });

      test('the list of sales to other countries', () {
        final abroad = invoice.copyWith(vatTotals: const [_reverseCharged]);
        onlyItsYear((from, to) =>
            recapitulativeStatement([abroad], from: from, to: to, reference: ActiveTaxReference.current).isNotEmpty);
      });

      test('a year with no posting misses it', () {
        onlyItsYear((from, to) =>
            refusedWhenEmpty(JournalPosted(const [], year: FiscalYear(from, addCalendarDays(to, -1))), [invoice]) is JournalNothingPosted);
      });

      test('the month the sales report opens on', () {
        expect(salesReportMonth(null, [invoice]).from, DateTime(year, year == 2026 ? 12 : 1));
      });

      test('its posting has that day and the accounts in force on it', () {
        final set = postingsOf(invoices: [invoice], matches: const {}, book: _book(), groupOf: (_) => '');
        expect(set.blockers, isEmpty);
        expect(set.postings.single.date, DateTime.parse(c.day));
        expect(set.postings.single.lines.map((l) => l.accountCode), contains('7060${year - 2000}'));
      });

      test('what I have to pay and what my business is owed name that day', () {
        final mine = FinanceInvoice.fromJson({
          'id': 'i', 'workspace_id': c.business, 'currency': 'EUR', 'state': 'open',
          'issued_at': c.issuedAt, 'workspace_timezone': c.zone,
        });
        final owed = ReceivablesPage.fromJson({
          'rows': [
            {
              'invoice_id': 'i', 'issued_at': c.issuedAt, 'currency': 'EUR', 'total_cents': 1200, 'still_due_cents': 1200,
              'awaiting_cents': 0, 'state': 'to_collect',
            },
          ],
        }, clock: (at) => onBusinessClock(at, c.zone)).rows.single;
        for (final at in [mine.issuedAt, owed.issuedAt]) {
          expect(isoDay(at), c.day);
        }
      });

      test('the statement a customer is sent names that day', () {
        final statement = CustomerStatement.fromJson({
          'member_id': 'm', 'as_of': '2027-02-01',
          'currencies': [
            {
              'currency': 'EUR', 'still_due_cents': 1200, 'unapplied_cents': 0, 'balance_cents': 1200, 'credits': <Object>[],
              'invoices': [
                {
                  'invoice_id': 'i', 'number': 'INV-1', 'issued_at': c.issuedAt, 'total_cents': 1200, 'still_due_cents': 1200,
                  'state': 'open', 'allocations': <Object>[],
                },
              ],
            },
          ],
        }, clock: (at) => onBusinessClock(at, c.zone));
        final data = customerStatementReportData(
          statement.currencies.single,
          StatementLetter(customerName: 'Ana', customerAddress: '', issued: DateTime(2027, 2), issuedBy: ''),
          asOf: statement.asOf,
          locale: 'en',
        );
        expect((data['rows']! as List).first, containsPair('issued', c.printed));
      });

      test('without a date of its own it is due so many calendar days after that day', () {
        final page = _onPage(invoice, c.zone, DateTime.parse(c.issuedAt));
        expect(page.dueOn, addCalendarDays(DateTime.parse(c.day), DunningRules.defaults.firstAfterDays));
      });

      test('the date it is due stays the date it is', () {
        final page = _onPage(invoice.copyWith(dueOn: DateTime(2027, 1, 31)), c.zone, DateTime.utc(2027, 2, 2, 12));
        expect(page, (dueOn: DateTime(2027, 1, 31), daysLate: 2));
      });
    });
  }

  test('till receipts have a day and no hour: they stand before the invoices of that day, wherever the device is', () {
    final [paris, _] = invoiceDayCases;
    final invoice = invoiceOfDayCase(paris);
    RegisterDocument till(String number, DateTime day) => RegisterDocument(
      number: number, issuedAt: day, currency: 'EUR', totalCents: 100, vatTotals: const [], receipts: RegisterReceipts(last: number),
    );
    final documents = registerDocuments(
      [...registerDocumentsOf([invoice], const []), till('T-3', DateTime(2027, 1, 2)), till('T-2', DateTime(2027)), till('T-1', DateTime(2027))],
      from: DateTime(2027),
      to: DateTime(2028),
    );
    expect(documents.map((d) => d.number), ['T-2', 'T-1', 'INV-1', 'T-3']);
  });

  test('a reminder over the last Sunday of March counts the same days as the page Invoices', () {
    const zone = 'Europe/Paris';
    // half past midnight on Saturday the 27th; the night to Sunday the 28th has 23 hours, and the day in UTC is the 26th
    final invoice = invoiceOfDayCase((
      business: 'paris', zone: zone, issuedAt: '2027-03-26T23:30:00+00:00', day: '2027-03-27', printed: '',
    ));
    // a quarter past midnight on Monday the 29th: 46 hours and three quarters later, two calendar days
    final now = DateTime.utc(2027, 3, 28, 22, 15);
    final letter = reminderReportData(
      const ReportStrings(),
      ReminderFacts(now: onBusinessClock(now, zone)),
      invoice,
      level: 1,
      reference: ActiveTaxReference.current,
    );
    expect(letter['issued'], 'Mar 27, 2027');
    expect(letter['reminder_date'], 'Mar 29, 2027');
    expect(letter['days_open'], 2);
    // due on the day it was issued, the page counts the days late from that day
    expect(_onPage(invoice, zone, now, rules: const DunningRules(firstAfterDays: 0)).daysLate, letter['days_open']);
  });
}
