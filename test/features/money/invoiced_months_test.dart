// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The month an invoice counts in, and which invoices count at all: the rule
// the pages and the Demo share with the server.
import 'package:deskilo/core/time/business_day.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/domain/invoiced_months.dart';
import 'package:deskilo/features/money/domain/register_period.dart';
import 'package:deskilo/features/money/presentation/invoicing/receivables_adapter.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// An invoice [id] of the billing month [period], issued at [issued].
Invoice _invoice(
  String id, {
  String? period,
  DateTime? issued,
  int cents = 10000,
  String? creditOf,
  InvoiceKind kind = InvoiceKind.full,
  bool voided = false,
}) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'F-$id',
  issuedAt: issued ?? DateTime.utc(2026, 5, 10, 9),
  period: period,
  title: id,
  lines: const [],
  totalCents: cents,
  currency: 'EUR',
  memberName: 'Ana Martin',
  memberAddress: '',
  workspaceName: 'Test Space',
  workspaceAddress: '',
  issuerName: 'Flo',
  signature: 'f' * 64,
  creditOfInvoiceId: creditOf,
  kind: kind,
  voidedAt: voided ? DateTime.utc(2026, 5, 20) : null,
);

/// 23:30 on the last of May in New York, when it is June already in Paris and in UTC.
DateTime _lastOfMay(String zone) => onBusinessClock(DateTime.utc(2026, 6, 1, 3, 30), zone);

void main() {
  test('the billing month, else the month of issue on the clock of the business', () {
    expect(countedMonthOf(_invoice('a', period: '2026-04')), '2026-04');
    expect(countedMonthOf(_invoice('b', issued: _lastOfMay('America/New_York'))), '2026-05');
    expect(countedMonthOf(_invoice('c', period: '', issued: _lastOfMay('America/New_York'))), '2026-05');
    expect(countedMonthOf(_invoice('d', issued: _lastOfMay('Europe/Paris'))), '2026-06');
  });

  test('the last half hour of a month, where the day begins before UTC and where it ends after it', () {
    String monthAt(DateTime issued, String zone) => countedMonthOf(_invoice('e', issued: onBusinessClock(issued, zone)));
    // 23:30 on 31 March and 00:30 on 1 April in Auckland: one day in Honolulu
    final [lastOfMarch, firstOfApril] = [DateTime.utc(2026, 3, 31, 10, 30), DateTime.utc(2026, 3, 31, 11, 30)];
    expect([for (final at in [lastOfMarch, firstOfApril]) monthAt(at, 'Pacific/Auckland')], ['2026-03', '2026-04']);
    expect([for (final at in [lastOfMarch, firstOfApril]) monthAt(at, 'Pacific/Honolulu')], ['2026-03', '2026-03']);
    // 23:30 on 30 April and 00:30 on 1 May in Honolulu: one day in Auckland
    final [lastOfApril, firstOfMay] = [DateTime.utc(2026, 5, 1, 9, 30), DateTime.utc(2026, 5, 1, 10, 30)];
    expect([for (final at in [lastOfApril, firstOfMay]) monthAt(at, 'Pacific/Honolulu')], ['2026-04', '2026-05']);
    expect([for (final at in [lastOfApril, firstOfMay]) monthAt(at, 'Pacific/Auckland')], ['2026-05', '2026-05']);
  });

  test('a credit note counts in the month it was issued, whatever month its invoice is for', () {
    expect(countedMonthOf(_invoice('n', period: '2026-03', creditOf: 'a', cents: -500)), '2026-05');
  });

  test('a voided invoice, its credit note and a settlement do not count; what the settlement carries does', () {
    final counted = countedInvoices([
      _invoice('kept'),
      _invoice('void', voided: true),
      _invoice('of-void', creditOf: 'void', cents: -10000),
      _invoice('of-kept', creditOf: 'kept', cents: -2000),
      _invoice('settlement', kind: InvoiceKind.settlement),
      _invoice('regrouped').copyWith(settledByInvoiceId: 'settlement'),
      _invoice('of-settlement', creditOf: 'settlement', cents: -500),
    ]);
    expect([for (final i in counted) i.id], ['kept', 'of-kept', 'regrouped', 'of-settlement']);
  });

  test('page Invoices gives each document its month, and none to one that does not count', () {
    final read = ReceivablesReader(
      matches: const {},
      reminders: const {},
      rules: DunningRules.defaults,
      now: DateTime.utc(2026, 6, 15),
      dayOf: (at) => businessDateOf(at, 'America/New_York'),
    ).read([
      _invoice('billed', period: '2026-04'),
      _invoice('single', issued: _lastOfMay('America/New_York')),
      _invoice('void', voided: true),
      _invoice('of-void', creditOf: 'void', cents: -10000),
    ]);
    expect({for (final r in read) r.invoiceId: r.countedMonth}, {
      'billed': '2026-04',
      'single': '2026-05',
      'void': null,
      'of-void': null,
    });
    // what is left to pay of it changes, its month does not
    expect(read.first.withOpenMinor(1).countedMonth, '2026-04');
  });

  test('the register opened on months lists the invoices behind the figure; opened on days, those issued on them', () {
    final all = [
      _invoice('april', period: '2026-04'),
      _invoice('may', period: '2026-05', issued: DateTime(2026, 6, 2, 9)),
      _invoice('single'),
      _invoice('void', voided: true),
    ];
    List<String> listed(String from, String to) => [
      for (final i in RegisterPeriod.parse(from, to)!.listed(all)) i.id,
    ];
    expect(listed('2026-05', '2026-05'), ['may', 'single']);
    expect(listed('2026-05-01', '2026-05-31'), ['april', 'single', 'void']);
  });
}
