// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The month an invoice counts in, and which invoices count at all: the rule
// the pages and the Demo share with the server.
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

/// The clock of a business four hours behind UTC.
DateTime _behind(DateTime at) => at.toUtc().subtract(const Duration(hours: 4));

void main() {
  test('the billing month, else the month of issue on the clock of the business', () {
    expect(countedMonthOf(_invoice('a', period: '2026-04')), '2026-04');
    // 23:30 on the last of May in the business is June in UTC
    final late = DateTime.utc(2026, 6, 1, 3, 30);
    expect(countedMonthOf(_invoice('b', issued: late), wall: _behind), '2026-05');
    expect(countedMonthOf(_invoice('c', period: '', issued: late), wall: _behind), '2026-05');
    expect(countedMonthOf(_invoice('d', issued: late), wall: (at) => at.toUtc()), '2026-06');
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
    ]);
    expect([for (final i in counted) i.id], ['kept', 'of-kept', 'regrouped']);
  });

  test('page Invoices gives each document its month, and none to one that does not count', () {
    final read = ReceivablesReader(
      matches: const {},
      reminders: const {},
      rules: DunningRules.defaults,
      now: DateTime.utc(2026, 6, 15),
      dayOf: (at) {
        final wall = _behind(at);
        return DateTime(wall.year, wall.month, wall.day);
      },
    ).read([
      _invoice('billed', period: '2026-04'),
      _invoice('single', issued: DateTime.utc(2026, 6, 1, 3, 30)),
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
