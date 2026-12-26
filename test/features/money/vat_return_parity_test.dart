// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2357 — the Dart tax-point engine and its SQL twin compute the same
// return. The declaration stores the server's figures
// (`compute_vat_return`, migration 0402); the VAT report, the FEC and
// DATEV still read this engine. Both are pinned to ONE fixture: the
// invoices, payments and expected figures below are those of
// `supabase/tests/database/166_vat_return.sql`, so a change to either
// side that moves a cent fails one of the two files.
//
// France on receipts: a half-paid two-rate invoice, a settlement paid
// for its source, a refunded credit note, an invoice that printed the
// debits option, reverse-charged, exempt and zero-rated sales, a voided
// and an unpaid invoice. Germany on the service period: September
// services paid on 2 September, on 20 August, and unpaid.
//
// And the period lock (0406, `169_vat_period_locks.sql`): a filed
// September whose unpaid invoice is voided in October — October carries
// the difference as a correction of the September return, and once
// October is filed November corrects nothing again.
//
// And input VAT (0408, `170_input_vat.sql`): the base and the deductible
// share of an expense, rounded as the server rounds them; and the
// acquisition tax of a service bought abroad (`0605_ch_mwst_205_383.sql`).
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/accounting_view.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_tax_points.dart';
import 'package:deskilo/features/money/domain/vat_input.dart';
import 'package:deskilo/features/money/domain/vat_input_amounts.dart';
import 'package:deskilo/features/money/domain/vat_period_lock.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'goods_due_fixture.dart';
import 'supplier_bill_vat_fixture.dart';

const _receipts = {'seller_country': 'FR', 'vat_exigibility': 'payment'};
const _debits = {'seller_country': 'FR', 'vat_exigibility': 'invoice'};
const _german = {'seller_country': 'DE', 'vat_exigibility': 'invoice'};

/// 10:00 UTC, as the SQL fixture stores every instant.
DateTime _at(int month, int day) => DateTime.utc(2026, month, day, 10);

Invoice _invoice(
  String number,
  DateTime issuedAt,
  List<(int, double, String)> lines, {
  Map<String, Object?> legal = _receipts,
  String? period,
  InvoiceKind kind = InvoiceKind.full,
  DateTime? voidedAt,
  List<SettledSource> settles = const [],
}) {
  final total = lines.fold(0, (sum, l) => sum + l.$1);
  return Invoice(
    id: number,
    workspaceId: 'ws',
    memberId: 'm',
    number: number,
    issuedAt: issuedAt,
    period: period,
    title: number,
    lines: [
      for (final l in lines)
        InvoiceLine(label: number, amountCents: l.$1, vatPercent: l.$2),
    ],
    kind: kind,
    settles: settles,
    legalSnapshot: legal,
    vatTotals: [
      for (final l in {for (final l in lines) l.$2: l.$3}.entries)
        InvoiceVatTotal(
          percent: l.key,
          category: l.value,
          grossCents: 0,
          netCents: 0,
          vatCents: 0,
        ),
    ],
    totalCents: total,
    currency: 'EUR',
    memberName: 'M',
    memberAddress: '',
    workspaceName: 'Return',
    workspaceAddress: '',
    issuerName: 'M',
    signature: 's',
    voidedAt: voidedAt,
  );
}

InvoiceMatch _paid(String id, int cents, DateTime on) => InvoiceMatch(
  invoiceId: id,
  paidCents: cents,
  resolution: 'exact',
  matchedAt: on,
);

/// The France fixture, through the accountant's view as the server sees it.
({List<Invoice> invoices, Map<String, InvoiceMatch> matches}) _france() {
  final invoices = [
    _invoice('F-A', _at(8, 20), [(12000, 20, 'S'), (3300, 10, 'S')]),
    _invoice('F-AE', _at(9, 10), [(50000, 0, 'AE')]),
    _invoice('F-E', _at(9, 15), [(8000, 0, 'E')]),
    _invoice('F-Z', _at(9, 16), [(3000, 0, 'Z')]),
    _invoice('CN-1', _at(9, 18), [(-2400, 20, 'S')]),
    _invoice(
      'S-1',
      _at(9, 1),
      [(2400, 20, 'S')],
      kind: InvoiceKind.settlement,
      settles: const [
        SettledSource(
          invoiceId: 'F-G',
          number: 'F-G',
          totalCents: 2400,
        ),
      ],
    ),
    _invoice('F-G', _at(8, 25), [(2400, 20, 'S')]),
    _invoice('F-D', _at(9, 22), [(1200, 20, 'S')], legal: _debits),
    _invoice('F-V', _at(9, 3), [(9900, 20, 'S')], voidedAt: _at(9, 4)),
    _invoice('F-U', _at(9, 20), [(6000, 20, 'S')]),
  ];
  return accountingView(invoices, {
    'F-A': _paid('F-A', 15300, _at(10, 3)),
    'F-AE': _paid('F-AE', 50000, _at(9, 12)),
    'F-E': _paid('F-E', 8000, _at(9, 15)),
    'F-Z': _paid('F-Z', 3000, _at(9, 20)),
    'CN-1': _paid('CN-1', 2400, _at(9, 25)),
    'S-1': _paid('S-1', 2400, _at(9, 8)),
  });
}

final _instalments = {
  'F-A': [TaxPointPayment(_at(9, 5), 7650), TaxPointPayment(_at(10, 3), 7650)],
};

/// compute_vat_return's line shape: per (rate, category, tax point,
/// credit note), in its order.
List<(double, String, DateTime, bool, int, int, int, int)> _lines(
  List<Invoice> invoices,
  List<VatTaxPointAmount> amounts,
  DateTime start,
  DateTime end,
) {
  final byId = {for (final i in invoices) i.id: i};
  final sums = <(double, String, DateTime, bool), (int, int, Set<String>)>{};
  for (final a in amounts) {
    if (!a.within(start, end)) continue;
    final invoice = byId[a.invoiceId]!;
    final category = invoice.vatTotals
        .firstWhere((t) => t.percent == a.percent)
        .category;
    final key = (a.percent, category, a.on, invoice.isCreditNote);
    final seen = sums[key] ?? (0, 0, <String>{});
    sums[key] = (
      seen.$1 + a.grossCents,
      seen.$2 + a.netCents,
      seen.$3..add(a.invoiceId),
    );
  }
  final keys = sums.keys.toList()
    ..sort((x, y) {
      final byRate = y.$1.compareTo(x.$1);
      if (byRate != 0) return byRate;
      final byCategory = x.$2.compareTo(y.$2);
      if (byCategory != 0) return byCategory;
      final byDay = x.$3.compareTo(y.$3);
      if (byDay != 0) return byDay;
      return (x.$4 ? 1 : 0).compareTo(y.$4 ? 1 : 0);
    });
  return [
    for (final k in keys)
      (
        k.$1,
        k.$2,
        k.$3,
        k.$4,
        sums[k]!.$1,
        sums[k]!.$2,
        sums[k]!.$1 - sums[k]!.$2,
        sums[k]!.$3.length,
      ),
  ];
}

void main() {
  tearDown(WorkspaceTime.reset);

  group('France on receipts — the 166_vat_return.sql fixture', () {
    setUp(() => WorkspaceTime.install('Europe/Paris'));

    List<VatTaxPointAmount> ledger() {
      final view = _france();
      return vatTaxPointLedger(
        view.invoices,
        matches: view.matches,
        instalments: _instalments,
        basis: vatTaxPointBasis('FR', null, reference: ActiveTaxReference.current), dayOf: WorkspaceTime.dateOf, reference: ActiveTaxReference.current,);
    }

    test('September: the same lines compute_vat_return returns', () {
      final view = _france();
      expect(
        _lines(
          view.invoices,
          ledger(),
          DateTime(2026, 9),
          DateTime(2026, 9, 30),
        ),
        [
          (20.0, 'S', DateTime(2026, 9, 5), false, 6000, 5000, 1000, 1),
          (20.0, 'S', DateTime(2026, 9, 8), false, 2400, 2000, 400, 1),
          (20.0, 'S', DateTime(2026, 9, 22), false, 1200, 1000, 200, 1),
          (20.0, 'S', DateTime(2026, 9, 25), true, -2400, -2000, -400, 1),
          (10.0, 'S', DateTime(2026, 9, 5), false, 1650, 1500, 150, 1),
          (0.0, 'AE', DateTime(2026, 9, 12), false, 50000, 50000, 0, 1),
          (0.0, 'E', DateTime(2026, 9, 15), false, 8000, 8000, 0, 1),
          (0.0, 'Z', DateTime(2026, 9, 20), false, 3000, 3000, 0, 1),
        ],
      );
    });

    test('the totals save_vat_declaration stores', () {
      final amounts = ledger();
      final lines = vatDeclarationLinesOf(
        amounts,
        DateTime(2026, 9),
        DateTime(2026, 9, 30),
      );
      expect(lines.fold(0, (s, l) => s + l.netCents), 68500);
      expect(lines.fold(0, (s, l) => s + l.vatCents), 1350);
      expect(
        {
          for (final a in amounts)
            if (a.within(DateTime(2026, 9), DateTime(2026, 9, 30))) a.invoiceId,
        },
        {'F-A', 'F-G', 'F-D', 'CN-1', 'F-AE', 'F-E', 'F-Z'},
        reason:
            'the settlement, the voided and the unpaid invoice count '
            'for nothing',
      );
    });

    test('October holds the other half; August nothing', () {
      final view = _france();
      expect(
        _lines(
          view.invoices,
          ledger(),
          DateTime(2026, 10),
          DateTime(2026, 10, 31),
        ).map((l) => (l.$1, l.$5, l.$6)),
        [(20.0, 6000, 5000), (10.0, 1650, 1500)],
      );
      expect(
        _lines(
          view.invoices,
          ledger(),
          DateTime(2026, 8),
          DateTime(2026, 8, 31),
        ),
        isEmpty,
      );
    });
  });

  group('Germany on the service period — the same fixture', () {
    setUp(() => WorkspaceTime.install('Europe/Berlin'));

    List<VatTaxPointAmount> ledger() {
      final invoices = [
        for (final n in ['D-1', 'D-2'])
          _invoice(
            n,
            _at(8, 25),
            [(12000, 19, 'S')],
            legal: _german,
            period: '2026-09',
          ),
        _invoice(
          'D-3',
          _at(8, 25),
          [(5950, 19, 'S')],
          legal: _german,
          period: '2026-09',
        ),
      ];
      return vatTaxPointLedger(
        invoices,
        matches: {
          'D-1': _paid('D-1', 12000, _at(9, 2)),
          'D-2': _paid('D-2', 12000, _at(8, 20)),
        },
        basis: vatTaxPointBasis('DE', null, reference: ActiveTaxReference.current), dayOf: WorkspaceTime.dateOf, reference: ActiveTaxReference.current,);
    }

    test('paid 2 September: September; unpaid: the end of the month', () {
      final september = [
        for (final a in ledger())
          if (a.within(DateTime(2026, 9), DateTime(2026, 9, 30)))
            (a.on, a.grossCents, a.netCents, a.vatCents),
      ];
      expect(september, [
        (DateTime(2026, 9, 2), 12000, 10084, 1916),
        (DateTime(2026, 9, 30), 5950, 5000, 950),
      ]);
    });

    test('paid 20 August, before the service: August', () {
      final august = [
        for (final a in ledger())
          if (a.within(DateTime(2026, 8), DateTime(2026, 8, 31)))
            (a.on, a.grossCents, a.vatCents),
      ];
      expect(august, [(DateTime(2026, 8, 20), 12000, 1916)]);
    });
  });

  group('a filed period is locked — the 169_vat_period_locks.sql fixture', () {
    setUp(() => WorkspaceTime.install('Europe/Berlin'));

    List<Invoice> invoices({bool voided = false}) => [
      _invoice('D-1', _at(8, 25), [(12000, 19, 'S')],
          legal: _german, period: '2026-09'),
      _invoice('D-3', _at(8, 25), [(5950, 19, 'S')],
          legal: _german,
          period: '2026-09',
          voidedAt: voided ? _at(10, 5) : null),
      _invoice('D-5', _at(9, 25), [(2380, 19, 'S')],
          legal: _german, period: '2026-10'),
    ];
    List<VatTaxPointAmount> ledger({bool voided = false}) => vatTaxPointLedger(
      invoices(voided: voided),
      matches: {'D-1': _paid('D-1', 12000, _at(9, 2))},
      basis: vatTaxPointBasis('DE', null, reference: ActiveTaxReference.current), dayOf: WorkspaceTime.dateOf, reference: ActiveTaxReference.current,);
    final september = VatPeriodLock(
      declarationId: 'SEP',
      start: DateTime(2026, 9),
      end: DateTime(2026, 9, 30),
      filedAt: _at(10, 1),
    );
    final october = VatPeriodLock(
      declarationId: 'OCT',
      start: DateTime(2026, 10),
      end: DateTime(2026, 10, 31),
      filedAt: _at(11, 1),
    );
    (DateTime, int, int, int, String) row(VatReturnAmount a) =>
        (a.on, a.grossCents, a.netCents, a.vatCents, a.corrects);

    test('filing September records what it declared, per invoice', () {
      final filed = vatReturnAmountsOf(
        ledger(),
        start: september.start,
        end: september.end,
      );
      expect(
        vatDeclaredBy(filed).map((d) => d.grossCents).toList()..sort(),
        [5950, 12000],
      );
      expect(
        vatReturnAmountsOf(
          ledger(),
          start: october.start,
          end: october.end,
          locks: [september],
          declared: vatDeclaredBy(filed),
        ).where((a) => a.isCorrection),
        isEmpty,
        reason: 'nothing changed in September: October corrects nothing',
      );
    });

    test('a void after filing is a correction of September in October', () {
      final declared = vatDeclaredBy(
        vatReturnAmountsOf(
          ledger(),
          start: september.start,
          end: september.end,
        ),
      );
      final octoberReturn = vatReturnAmountsOf(
        ledger(voided: true),
        start: october.start,
        end: october.end,
        locks: [september],
        declared: declared,
      );
      expect(octoberReturn.map(row), [
        (DateTime(2026, 10, 31), 2380, 2000, 380, ''),
        (DateTime(2026, 9, 30), -5950, -5000, -950, 'SEP'),
      ]);
      expect(
        vatReturnAmountsOf(
          ledger(voided: true),
          start: september.start,
          end: september.end,
          locks: [september],
          declared: declared,
        ).map(row),
        [(DateTime(2026, 9, 2), 12000, 10084, 1916, '')],
        reason: 'recomputed, September no longer holds the voided invoice',
      );

      // October filed: November corrects nothing again.
      expect(
        vatReturnAmountsOf(
          ledger(voided: true),
          start: DateTime(2026, 11),
          end: DateTime(2026, 11, 30),
          locks: [september, october],
          declared: [...declared, ...vatDeclaredBy(octoberReturn)],
        ),
        isEmpty,
      );
    });

    test('the stored lines net the correction off October', () {
      final declared = vatDeclaredBy(
        vatReturnAmountsOf(
          ledger(),
          start: september.start,
          end: september.end,
        ),
      );
      final amounts = vatReturnAmountsOf(
        ledger(voided: true),
        start: october.start,
        end: october.end,
        locks: [september],
        declared: declared,
      );
      expect(amounts.fold(0, (s, a) => s + a.netCents), -3000);
      expect(amounts.fold(0, (s, a) => s + a.vatCents), -570);
      expect({for (final a in amounts) a.invoiceId}, {'D-5', 'D-3'});
    });
  });

  group('input VAT — the 170_input_vat.sql fixture', () {
    test('the base and the deductible share of each expense', () {
      expect(vatInputSplit(12000, 20, 100), (netCents: 10000, deductibleCents: 2000));
      expect(vatInputSplit(12000, 20, 50), (netCents: 10000, deductibleCents: 1000));
      expect(vatInputSplit(1100, 10, 100), (netCents: 1000, deductibleCents: 100));
      expect(vatInputSplit(6000, 5.5, 80), (netCents: 5687, deductibleCents: 250));
    });

    test('the September return: 20.00 collected, 31.00 deducted', () {
      final deducted = [
        vatInputSplit(12000, 20, 100),
        vatInputSplit(12000, 20, 50),
        vatInputSplit(1100, 10, 100),
      ].fold(0, (s, x) => s + x.deductibleCents);
      expect(deducted, 3100);
      expect(2000 - deducted, -1100, reason: 'a credit of 11.00');
    });

    test('a share outside 0..100 is held to it', () {
      expect(vatInputSplit(12000, 20, 150).deductibleCents, 2000);
      expect(vatInputSplit(12000, 20, -5).deductibleCents, 0);
    });
  });

  group('acquisition tax — the 0605_ch_mwst_205_383.sql fixture', () {
    test('the tax owed on the amount and the share deducted', () {
      expect(vatAcquisitionSplit(10000, 8.1, 100), (taxCents: 810, deductibleCents: 810));
      expect(vatAcquisitionSplit(2000, 8.1, 50), (taxCents: 162, deductibleCents: 81));
      expect(vatAcquisitionSplit(500, 8.1, 50), (taxCents: 41, deductibleCents: 21),
          reason: '40.50 and 20.25, half away from zero');
      expect(vatAcquisitionSplit(-1000, 8.1, 100), (taxCents: -81, deductibleCents: -81));
    });

    test('the September return: 12.96 + 9.72 owed, 10.53 deducted', () {
      final owed = [
        vatAcquisitionSplit(10000, 8.1, 100),
        vatAcquisitionSplit(2000, 8.1, 50),
      ];
      final acquisition = owed.fold(0, (s, x) => s + x.taxCents);
      final deducted = owed.fold(0, (s, x) => s + x.deductibleCents) +
          vatInputSplit(2162, 8.1, 100).deductibleCents;
      expect(acquisition, 972);
      expect(deducted, 1053);
      expect(1296 + acquisition - deducted, 1215);
    });
  });

  group('the basis an invoice froze', () {
    final unpaid = _invoice('X', _at(9, 22), [(1200, 20, 'S')]);

    test('printed on receipts, it waits for the money on an invoice-date '
        'basis', () {
      expect(
        frozenTaxPointBasis(unpaid, VatTaxPointBasis.invoiceDate, reference: ActiveTaxReference.current),
        VatTaxPointBasis.receipt,
      );
    });

    test('printed on the debits, it is due when issued on receipts', () {
      expect(
        frozenTaxPointBasis(
          unpaid.copyWith(legalSnapshot: _debits),
          VatTaxPointBasis.receipt, reference: ActiveTaxReference.current,),
        VatTaxPointBasis.invoiceDate,
      );
    });

    test('a Spanish invoice on receipts keeps its country\'s backstop', () {
      expect(
        frozenTaxPointBasis(
          unpaid.copyWith(
            legalSnapshot: {
              'seller_country': 'ES',
              'vat_exigibility': 'payment',
            },
          ),
          const VatTaxPointBasis(VatTaxPointRule.servicePeriod), reference: ActiveTaxReference.current,),
        const VatTaxPointBasis(
          VatTaxPointRule.receipt,
          VatCashBackstop.endOfFollowingYear,
        ),
      );
    });

    test('no snapshot: the workspace basis', () {
      expect(
        frozenTaxPointBasis(
          unpaid.copyWith(legalSnapshot: null),
          VatTaxPointBasis.invoiceDate, reference: ActiveTaxReference.current,),
        VatTaxPointBasis.invoiceDate,
      );
    });
  });

  // #4162 (0943, `559_tax_point_frozen_line_net.sql`) -- a commercial line
  // declares the net the server froze on it, never a split recomputed from
  // its gross: 120.01 at 20 % frozen as 100.00 + 20.01 (the legacy split
  // would say 100.01). A legacy line and a version this reader cannot
  // interpret keep the split, as the SQL twin does.
  group('a commercial line\'s frozen net — the 559 fixture', () {
    setUp(() => WorkspaceTime.install('Europe/Paris'));

    Map<String, Object?> frozen({int version = 1}) => {
      'version': version,
      'line_id': 'l-1',
      'quantity': '1.5',
      'supply': 'general',
      'unit': {'code': 'hour', 'un_ece_code': 'HUR', 'label': 'h'},
      'unit_price': {
        'amount': '66.67',
        'currency': 'EUR',
        'basis': 'net',
        'base_quantity': '1',
      },
      'amounts': {
        'currency': 'EUR',
        'net_minor': '10000',
        'tax_minor': '2001',
        'gross_minor': '12001',
        'rule': 'half_up_per_line',
      },
    };

    Invoice withLine(String number, int day, CommercialLine? commercial) =>
        _invoice(number, _at(9, day), [(12001, 20, 'S')], legal: _debits)
            .copyWith(
              lines: [
                InvoiceLine(
                  label: number,
                  amountCents: 12001,
                  vatPercent: 20,
                  commercial: commercial,
                ),
              ],
            );

    test('the commercial invoice declares its frozen net; the others split', () {
      final v1 = commercialLineFromSnapshot(frozen());
      final future = commercialLineFromSnapshot(frozen(version: 2));
      expect(v1, isA<CommercialLineV1>());
      expect(future, isA<CommercialLineUnsupported>());
      final invoices = [
        withLine('FN-C', 10, v1),
        withLine('FN-L', 11, null),
        withLine('FN-U', 12, future),
      ];
      final amounts = vatTaxPointLedger(
        invoices,
        basis: vatTaxPointBasis('FR', null, reference: ActiveTaxReference.current),
        dayOf: WorkspaceTime.dateOf,
        reference: ActiveTaxReference.current,
      );
      expect(
        [for (final a in amounts) (a.on, a.grossCents, a.netCents, a.vatCents)],
        [
          (DateTime(2026, 9, 10), 12001, 10000, 2001),
          (DateTime(2026, 9, 11), 12001, 10001, 2000),
          (DateTime(2026, 9, 12), 12001, 10001, 2000),
        ],
      );
    });

    test('the printed net of the line is the frozen one', () {
      final line = withLine('FN-C', 10, commercialLineFromSnapshot(frozen()))
          .lines
          .single;
      expect(line.frozenNetMinor, 10000);
      expect(line.authoritativeNetCents, 10000);
      final legacy = withLine('FN-L', 11, null).lines.single;
      expect(legacy.frozenNetMinor, isNull);
      expect(legacy.authoritativeNetCents, 10001);
    });
  });

  group('goods at delivery, services when paid — the 903_goods_due_at_delivery.sql fixture', () {
    List<VatTaxPointAmount> ledger(List<Invoice> invoices, {VatTaxPointBasis basis = VatTaxPointBasis.receipt}) => vatTaxPointLedger(
      invoices,
      matches: dueMatches,
      basis: basis,
      reference: ActiveTaxReference.current,
      dayOf: dueDay,
    );

    test('INV-2026-0001, 3,736.80 of chairs and desks unpaid: 622.80 in December', () {
      final amounts = ledger([
        dueInvoice('INV-2026-0001', DateTime(2026, 12, 11), [dueLine('goods', 373680, 20, '2026-12-11')]),
      ]);
      expect(vatDeclarationLinesOf(amounts, DateTime(2026, 12), DateTime(2026, 12, 31)).map((l) => l.vatCents), [62280]);
    });

    for (final MapEntry(key: number, value: server) in dueOnServer.entries) {
      test('$number: $server', () {
        final amounts = ledger([dueInvoices.singleWhere((i) => i.number == number)]);
        expect(byMonth([for (final a in amounts) (a.on, a.vatCents)]), server);
      });
    }

    test('a German seller has one rule for both', () {
      final amounts = ledger([
        dueInvoice('GERMAN', DateTime(2026, 12, 5), legal: _german, [
          dueLine('goods', 60000, 20, '2026-12-05'),
          dueLine('general', 60000, 20, '2026-12-05'),
        ]),
      ], basis: const VatTaxPointBasis(VatTaxPointRule.servicePeriod));
      expect(byMonth([for (final a in amounts) (a.on, a.vatCents)]), '2026-12 20000');
    });

    test('goods without a day take the last day of the goods beside them, else the day of issue', () {
      String due(List<InvoiceLine> lines) => ledger([
        dueInvoice('X', DateTime(2027, 1, 5), lines),
      ]).map((a) => '${a.on.month}-${a.on.day} ${a.vatCents}').join(', ');
      expect(due([dueLine('goods', 12000, 20, null)]), '1-5 2000');
      expect(due([dueLine('goods', 12000, 20, null), dueLine('goods', 6000, 20, '2026-12-20'), dueLine('goods', 6000, 20, '2026-12-10')]),
          '12-10 1000, 12-20 3000');
    });

    test('one row per document, day and rate, also where goods and the money for a service meet', () {
      final amounts = ledger([
        dueInvoice('MIXED', DateTime(2027, 1, 10), [dueLine('goods', 60000, 20, '2027-01-10'), dueLine('general', 60000, 20, '2027-01-10')]),
      ]);
      expect(amounts.map((a) => (a.on, a.grossCents, a.vatCents)), [(DateTime(2027, 1, 10), 90000, 15000)]);
    });
  });

  group('the bills of suppliers — the 979_supplier_bill_vat.sql fixture', () {
    test('A, B, C: two bills, a bill against a sale, a share of one half', () {
      expect(_input([
        supplierBill('A1', DateTime(2026, 10, 5), [billLine(266400, 44400, 20, 44400)]),
        supplierBill('A2', DateTime(2026, 11, 5), [billLine(153600, 25600, 20, 25600)]),
      ], DateTime(2026, 10), DateTime(2026, 12, 31)), 70000);
      final lines = vatReturnLinesOf(vatReturnAmountsOf(
        [VatTaxPointAmount(invoiceId: 'i', on: DateTime(2025, 1, 9), percent: 20, grossCents: 40800, netCents: 34000, vatCents: 6800)],
        start: DateTime(2025), end: DateTime(2025, 3, 31),
        input: vatInputAmountsOf(purchases: [supplierBill('B', DateTime(2025, 2), [billLine(12000, 2000, 20, 2000)])]),
      ));
      expect([for (final l in lines) (l.direction, l.vatCents)], [('output', 6800), ('input', 2000)]);
      expect(vatReturnTotalsOf(lines), (netCents: 34000, vatCents: 4800));
      expect(_input([supplierBill('C', DateTime(2025, 5), [billLine(12000, 2000, 20, 1000)])], DateTime(2025, 4), DateTime(2025, 6, 30)), 1000);
    });

    test('D: a credit note is negative on its own day', () {
      final docs = [
        supplierBill('D', DateTime(2025, 3), [billLine(12000, 2000, 20, 2000)]),
        supplierBill('DC', DateTime(2025, 3, 10), [billLine(6000, 1000, 20, 1000)], kind: PurchaseKind.creditNote),
      ];
      expect(_input(docs, DateTime(2025, 3), DateTime(2025, 3, 31)), 1000);
      expect(_input(docs, DateTime(2025, 3, 10), DateTime(2025, 3, 10)), -1000);
    });

    test('E, P: a service counts with each payment, never before the bill', () {
      final e = supplierBill('E', DateTime(2024, 9), [billLine(100000, 16667, 20, 16667, service: true)],
          paid: [(33333, DateTime(2024, 9, 20)), (66667, DateTime(2024, 11, 10))]);
      expect(_input([e], DateTime(2024, 7), DateTime(2024, 9, 30)), 5556);
      expect(_input([e], DateTime(2024, 10), DateTime(2024, 12, 31)), 11111);
      final p = supplierBill('P', DateTime(2024, 3, 20), [billLine(12000, 2000, 20, 2000, service: true)],
          paid: [(5000, DateTime(2024, 3, 10))]);
      expect(_input([p], DateTime(2024, 3), DateTime(2024, 3, 19)), 0);
      expect(_input([p], DateTime(2024, 3, 20), DateTime(2024, 3, 20)), 833);
    });

    test('F: a bill of a filed quarter is a correction in the next return, once', () {
      final input = vatInputAmountsOf(purchases: [supplierBill('F', DateTime(2023, 3, 15), [billLine(12000, 2000, 20, 2000)])]);
      final locks = [VatPeriodLock(declarationId: 'q1', start: DateTime(2023), end: DateTime(2023, 3, 31), filedAt: DateTime(2023, 4, 10))];
      List<VatReturnAmount> q2([List<VatDeclaredAmount> declared = const []]) => vatReturnAmountsOf(const [],
          start: DateTime(2023, 4), end: DateTime(2023, 6, 30), locks: locks, declared: declared, input: input);
      final a = q2().single;
      expect((a.direction, a.corrects, a.vatCents, a.on), ('input', 'q1', 2000, DateTime(2023, 3, 15)));
      expect(q2(vatDeclaredBy(q2())), isEmpty);
    });

    test('G: a document an expense carries counts once', () {
      final carried = supplierBill('G', DateTime(2022, 8, 11), [billLine(6000, 1000, 20, 1000)],
          sources: const [PurchaseSource(kind: 'expense_event', id: 'coffee', role: 'origin')]);
      final amounts = vatInputAmountsOf(
        expenses: [
          (id: 'coffee', on: DateTime(2022, 8, 11), amountCents: 6000, percent: 20, deductiblePct: 100, asset: false,
              acquisition: false, receipt: const []),
        ],
        purchases: [carried],
      );
      expect([for (final a in amounts) (a.documentId, a.vatCents)], [('coffee', 1000)]);
    });

    test('HU: an undated bill counts on the day of its approval', () {
      final hu = supplierBill('HU', null, [billLine(1200, 200, 20, 200)], approved: DateTime(2022, 3, 31));
      expect(_input([hu], DateTime(2022, 3, 31), DateTime(2022, 3, 31)), 200);
    });

    test('J: what is not stated whole keeps the document out, with its reason', () {
      VatLeftOutReason? why(List<PurchaseLine> lines, {String currency = 'EUR'}) {
        final d = supplierBill('J', DateTime(2023, 5), lines, currency: currency);
        final reason = purchaseTaxProblem(d, functional: 'EUR');
        if (reason != null) expect(purchaseTaxPointsOf(d, functional: 'EUR'), isEmpty);
        return reason;
      }

      final good = billLine(2400, 400, 20, 400);
      expect(why([billLine(1200, 200, null, 200)]), VatLeftOutReason.noRate);
      expect(why([billLine(1200, 200, 20, null), good]), VatLeftOutReason.noShare);
      expect(why([billLine(12000, 2002, 20, 2002)]), VatLeftOutReason.taxNotRate);
      expect(why([good], currency: 'CHF'), VatLeftOutReason.noExchangeRate);
      expect(why([billLine(12000, 2001, 20, 2001)]), isNull);
    });

    test('K, KS: another currency at its rate; the parts give the whole', () {
      final rate = FxRate(base: 'CHF', quote: 'EUR', rate: ExactDecimal.parse('0.9'), source: 'manual', date: DateTime(2024, 5), version: '1');
      int tax(PurchaseDetail d) => vatInputAmountsOf(purchases: [d], functional: 'EUR', rates: {d.summary.id: rate})
          .fold(0, (s, a) => s + a.vatCents);
      expect(tax(supplierBill('K', DateTime(2024, 5), [billLine(120000, 20000, 20, 20000), billLine(6, 1, 20, 1)], currency: 'CHF')), 18001);
      expect(tax(supplierBill('KS', DateTime(2024, 5), [billLine(10001, 1667, 20, 1667, service: true)], currency: 'CHF',
          paid: [(3333, DateTime(2024, 5, 2)), (3333, DateTime(2024, 5, 3)), (3335, DateTime(2024, 5, 4))])), 1500);
    });

    test('M: a credit note set against an unpaid bill gives zero in sum', () {
      PurchaseDetail bill(List<(int, DateTime)> paid) =>
          supplierBill('M', DateTime(2022, 10), [billLine(12000, 2000, 20, 2000, service: true)], paid: paid);
      final note = supplierBill('MC', DateTime(2022, 10, 15), [billLine(6000, 1000, 20, 1000, service: true)],
          kind: PurchaseKind.creditNote, paid: [(6000, DateTime(2022, 10, 20))]);
      final set = (6000, DateTime(2022, 10, 20));
      expect(_input([bill([set]), note], DateTime(2022, 10), DateTime(2022, 12, 31)), 0);
      expect(_input([bill([set, (6000, DateTime(2022, 12))]), note], DateTime(2022, 10), DateTime(2022, 12, 31)), 1000);
    });
  });
}

/// The deductible tax of [purchases] from [start] to [end].
int _input(List<PurchaseDetail> purchases, DateTime start, DateTime end) => vatReturnAmountsOf(
  const [],
  start: start,
  end: end,
  input: vatInputAmountsOf(purchases: purchases),
).fold(0, (sum, a) => sum + a.vatCents);
