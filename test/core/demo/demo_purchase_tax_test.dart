// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's input VAT gives what the server gives: a bill needs its date and a tax that follows from its rate, the
// return deducts the approved bills, the tax of one can be stated afterwards, and the list names what is left out.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/book_profile_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/seed/demo_main_books_seed.dart';
import 'package:deskilo/core/demo/seed/demo_purchase_seed.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/purchase_tax_repository.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../features/money/purchase_bill_form_kit.dart';
import '../../features/money/supplier_bill_vat_fixture.dart';

const _ws = 'ws-1';
final _start = DateTime(2026, 4);
final _end = DateTime(2026, 6, 30);
final _day = DateTime(2026, 5, 4);

/// A statement for the first line: 20 percent, [tax] of it and [deductible] to deduct.
PurchaseTaxStatement _line(int tax, int deductible, {int no = 1, double rate = 20, bool? service}) =>
    (lineNo: no, ratePercent: rate, taxCents: tax, deductibleCents: deductible, isService: service);

/// A refusal of the tax port for [why], naming [field] and [reason].
Matcher _refused(PurchaseTaxRefusal why, [String field = '', String reason = '']) => throwsA(
  isA<PurchaseTaxRefused>().having((e) => (e.why, e.field, e.reason), 'refusal', (why, field, reason)),
);

/// A refusal of the purchases by a named field, as the server sends it.
Matcher _field(String field, String reason) => throwsA(
  isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkg11).having(
    (e) => jsonDecode(e.details! as String),
    'details',
    {'field': field, 'reason': reason},
  ),
);

void main() {
  late DemoMoney money;
  late FakePurchaseRepository purchases;

  setUp(() {
    money = DemoMoney(clock: () => DateTime(2026, 7, 10), events: FakeEventRepository());
    purchases = FakePurchaseRepository();
    FakeBookProfileRepository(money: money, purchases: purchases);
  });

  /// The input VAT lines of the quarter's return, prepared now, then what is to pay.
  Future<String> theReturn() async {
    await money.taxReporting.saveVatDeclaration(workspaceId: _ws, periodStart: _start, periodEnd: _end);
    final d = money.vatDeclarations.last;
    return '${[for (final l in d.lines) if (l.direction == 'input') l.vatCents]} ${d.totalVatCents}';
  }

  group('sending a bill', () {
    Future<PurchaseDetail> draft(DateTime? date) async => purchases.fetchDetail(
      _ws,
      await purchases.saveDraft(_ws, 'r', oneLineBill(grossCents: 12000, supplierId: 's', originalDate: date)),
    );

    test('without a date is refused at its field, and stays a draft', () async {
      final d = await draft(null);
      await expectLater(purchases.submitBill(_ws, d.summary.id, d.revision, 's'), _field('original_date', 'missing'));
      expect((await purchases.fetchDetail(_ws, d.summary.id)).summary.state, PurchaseState.draft);
    });

    test('with a tax that is not its rate is refused at its line', () async {
      final d = await draft(_day);
      purchases.held[0] = PurchaseDetail(
        summary: d.summary,
        revision: d.revision,
        lines: [billLine(12000, 1997, 20, 1997)],
        sources: const [],
      );
      await expectLater(purchases.submitBill(_ws, d.summary.id, d.revision, 's'), _field('lines[0].tax_cents', 'not_the_rate'));
    });

    test('with its date is sent', () async {
      final d = await draft(_day);
      expect(await purchases.submitBill(_ws, d.summary.id, d.revision, 's'), PurchaseState.pending);
    });
  });

  test('the return deducts an approved bill, and nothing once the feature is off', () async {
    purchases.held.add(supplierBill('B', _day, [billLine(12000, 2000, 20, 2000)]));
    expect(await theReturn(), '[2000] -2000');
    expect(money.vatDeclarations.last.invoiceCount, 0, reason: 'a purchase is no document of the sales');
    money.eventRepository!.inputVatOn = () => false;
    expect(await theReturn(), '[] 0');
  });

  test('stating the tax counts the bill, keeps what it cost and is in the history', () async {
    purchases.held.add(supplierBill('B', null, [billLine(12000, 2000, null, null)]));
    expect(await theReturn(), '[] 0');
    final answer = await purchases.taxes.stateTax(_ws, 'B', lines: [_line(2000, 1000)], requestId: 'q', originalDate: _day);
    expect(answer.originalDate, _day);
    expect(answer.lines, [(lineNo: 1, ratePercent: 20.0, taxCents: 2000, deductibleCents: 1000, isService: false)]);
    expect(await theReturn(), '[1000] -1000');
    expect(purchases.held.single.grossCents, 12000);
    final event = money.eventRepository!.events.singleWhere((e) => e.type == EventType.purchaseTaxQualified);
    expect((event.id, event.payload['purchase_id'], event.status), (answer.eventId, 'B', EventStatus.applied));
    // the same request again answers the same and writes nothing; another content under it is refused
    final again = await purchases.taxes.stateTax(_ws, 'B', lines: [_line(2000, 1000)], requestId: 'q', originalDate: _day);
    expect(again.eventId, answer.eventId);
    expect(money.eventRepository!.events.where((e) => e.type == EventType.purchaseTaxQualified), hasLength(1));
    await expectLater(
      purchases.taxes.stateTax(_ws, 'B', lines: [_line(2000, 0)], requestId: 'q'),
      _refused(PurchaseTaxRefusal.requestReused),
    );
  });

  test('a bill of 2,664.00 goes from left out to 444.00 in the return', () async {
    purchases.held.add(supplierBill('B', _day, [billLine(266400, 44400, null, null)]));
    final before = (await purchases.taxes.leftOut(_ws, _start, _end)).single;
    expect((before.number, before.reason, before.taxCents), ('B', VatLeftOutReason.noRate, 44400));
    expect(await theReturn(), '[] 0', reason: 'the return does not count what nobody stated');
    await purchases.taxes.stateTax(_ws, 'B', lines: [_line(44400, 44400)], requestId: 'q');
    expect(await purchases.taxes.leftOut(_ws, _start, _end), isEmpty);
    expect(await theReturn(), '[44400] -44400');
    expect(purchases.held.single.grossCents, 266400, reason: 'what is paid and owed stays as it is');
  });

  test('every refusal of a statement names its field and changes nothing', () async {
    purchases.held.addAll([
      supplierBill('B', _day, [billLine(12000, 2000, null, null)]),
      supplierBill('R', _day, [billLine(12000, 2000, null, null)], kind: PurchaseKind.memberReceipt),
    ]);
    Future<void> refuses(String id, List<PurchaseTaxStatement> lines, Matcher why, {DateTime? date}) => expectLater(
      purchases.taxes.stateTax(_ws, id, lines: lines, requestId: '$id $lines $date', originalDate: date),
      why,
    );
    const field = PurchaseTaxRefusal.field;
    await refuses('B', [], _refused(field, 'lines', 'missing'));
    await refuses('X', [_line(2000, 0)], _refused(field, 'purchase', 'unknown'));
    await refuses('R', [_line(2000, 0)], _refused(field, 'purchase', 'not_a_bill'));
    await refuses('B', [_line(2000, 0, no: 2)], _refused(field, 'lines[0].line_no', 'unknown'));
    await refuses('B', [_line(2000, 0), _line(2000, 0)], _refused(field, 'lines[1].line_no', 'twice'));
    await refuses('B', [_line(12001, 0)], _refused(field, 'lines[0].tax_cents', 'out_of_range'));
    await refuses('B', [_line(2000, 0, rate: 0)], _refused(field, 'lines[0].tax_rate_percent', 'missing'));
    await refuses('B', [_line(1998, 0)], _refused(field, 'lines[0].tax_cents', 'not_the_rate'));
    await refuses('B', [_line(2000, 2001)], _refused(field, 'lines[0].recoverable_tax_cents', 'out_of_range'));
    await refuses('B', [_line(2000, 0)], _refused(field, 'original_date', 'already_stated'), date: DateTime(2026, 5, 5));
    await refuses('B', [_line(2000, 0)], _refused(field, 'original_date', 'in_future'), date: DateTime(2026, 7, 11));
    purchases.mayDecide = (_) => false;
    await refuses('B', [_line(2000, 0)], _refused(PurchaseTaxRefusal.noRight));
    expect(purchases.held.first.lines.single.taxRatePercent, isNull);
    expect(money.eventRepository!.events, isEmpty);
  });

  test('a draft is not stated, and one\'s own bill is for another person or recorded as decided alone', () async {
    final id = await purchases.saveDraft(
      _ws,
      'r',
      oneLineBill(grossCents: 12000, supplierId: 's', reference: 'OWN', originalDate: _day),
    );
    await expectLater(
      purchases.taxes.stateTax(_ws, id, lines: [_line(2000, 0)], requestId: 'a'),
      _refused(PurchaseTaxRefusal.notApproved),
    );
    var others = [(id: 'member-9', name: 'Ana', rights: {'approveExpenses'})];
    purchases.decisionFacts = (_) async => (
      people: [(id: purchases.actor(), name: 'Me', rights: {'approveExpenses'}), ...others],
      limitUnits: 0,
      checkerUnits: 0,
      settingsOn: true,
      testSide: false,
      practises: false,
      now: DateTime(2026, 7, 10),
    );
    final records = <DemoSoleRecord>[];
    purchases.onSoleDecision = (_, r) => records.add(r);
    final d = purchases.held.single;
    purchases.held[0] = PurchaseDetail(
      summary: supplierBill(id, _day, d.lines).summary,
      revision: 1,
      lines: [billLine(12000, 2000, null, null)],
      sources: const [],
    );
    await expectLater(
      purchases.taxes.stateTax(_ws, id, lines: [_line(2000, 0)], requestId: 'b'),
      throwsA(
        isA<PurchaseTaxRefused>()
            .having((e) => e.why, 'why', PurchaseTaxRefusal.ownBill)
            .having((e) => e.waits.who, 'who can', ['Ana']),
      ),
    );
    expect(records, isEmpty);
    others = [];
    await purchases.taxes.stateTax(_ws, id, lines: [_line(2000, 0)], requestId: 'c');
    expect(records.single.what.wire, 'bill_tax_stated');
  });

  test('the return takes the tax of a credit note back once, also when its bill was paid and a later bill used it', () async {
    /// A document of the supplier with the figures of the server's fixture; a note names the bill B.
    PurchaseDetail doc(String id, PurchaseLine line, {bool note = false}) => PurchaseDetail(
      summary: PurchaseSummary(
        id: id,
        kind: note ? PurchaseKind.creditNote : PurchaseKind.bill,
        state: PurchaseState.draft,
        category: '',
        reference: id,
        currency: 'EUR',
        grossCents: line.grossCents,
        originalDate: _day,
        supplierId: 's',
      ),
      revision: 1,
      lines: [line],
      sources: const [],
      originalDocumentId: note ? 'B' : null,
    );
    purchases
      ..addApprovedBill(doc('LATER', billLine(79343, 4136, 5.5, 4136)), 's')
      ..addApprovedBill(doc('B', billLine(79343, 4136, 5.5, 4136)), 's', payments: [
        SettlementAllocation(
          id: 'paid', isReversal: false, amountCents: 75000, method: 'cash', reference: '', paidOn: _day),
      ])
      ..add(doc('N', billLine(9759, 509, 5.5, 509), note: true));
    await purchases.applyCreditNote(_ws, 'N', 1, 'a');
    expect(await theReturn(), startsWith('[${2 * 4136 - 509}]'));
    final credit = (await purchases.fetchSupplierCredits(_ws)).single;
    expect(credit.leftCents, 5416);
    await purchases.useSupplierCredit(
      _ws,
      SupplierCreditCommand(
        creditId: credit.creditId!, obligationId: 'demo-payable-LATER', revision: 1, amountCents: 5416, requestId: 'u'),
    );
    expect(await theReturn(), startsWith('[${2 * 4136 - 509}]'));
  });

  test('the list names each bill the return leaves out, and why', () async {
    purchases.held.addAll([
      supplierBill('OK', _day, [billLine(12000, 2000, 20, 2000)]),
      supplierBill('RATE', _day, [billLine(12000, 2000, null, 2000)]),
      supplierBill('SHARE', _day, [billLine(12000, 2000, 20, null)], kind: PurchaseKind.creditNote),
      supplierBill('OFF', _day, [billLine(12000, 1900, 20, 1900)]),
      supplierBill('USD', _day, [billLine(12000, 2000, 20, 2000)], currency: 'USD'),
      supplierBill('DATE', null, [billLine(12000, 2000, 20, 2000)]),
      supplierBill('OLD', DateTime(2025, 5, 4), [billLine(12000, 2000, null, null)]),
    ]);
    purchases.approvedOn['DATE'] = DateTime(2026, 6);
    final out = await purchases.taxes.leftOut(_ws, _start, _end);
    expect({for (final l in out) l.number: (l.reason, l.taxCents)}, {
      'RATE': (VatLeftOutReason.noRate, 2000),
      'SHARE': (VatLeftOutReason.noShare, -2000),
      'OFF': (VatLeftOutReason.taxNotRate, 1900),
      'USD': (VatLeftOutReason.noExchangeRate, 2000),
      'DATE': (VatLeftOutReason.noDate, 2000),
    });
    money.vatDeclarations.add(
      VatDeclaration(
        id: 'f',
        workspaceId: _ws,
        periodStart: DateTime(2025, 4),
        periodEnd: DateTime(2025, 6, 30),
        status: 'filed',
        lines: const [],
        totalNetCents: 0,
        totalVatCents: 0,
        currency: 'EUR',
        invoiceCount: 0,
        createdAt: DateTime(2025, 7, 5),
      ),
    );
    expect(
      [for (final l in await purchases.taxes.leftOut(_ws, _start, _end)) l.number],
      contains('OLD'),
      reason: 'a bill of a filed period still waits for its tax',
    );
    await expectLater(purchases.taxes.leftOut(_ws, _end, _start), _refused(PurchaseTaxRefusal.badPeriod));
    purchases.ownOnlyFor = () => 'member-1';
    await expectLater(purchases.taxes.leftOut(_ws, _start, _end), _refused(PurchaseTaxRefusal.noRight));
  });

  test('the Demo\'s filed returns deduct its bills, and the next one corrects none of them', () async {
    final fixture = DemoFixture.build(now: DateTime(2026, 12, 23, 10));
    final purchasing = seedDemoPurchasing(
      fixture.seededAt,
      money: fixture.money,
      plan: (fixture.workspaces, fixture.floorPlan),
      actor: () => fixture.activeMemberId,
    );
    demoMainBooks(fixture, purchasing);
    final filed = fixture.money.vatDeclarations.firstWhere((d) => d.isFiled);
    expect(filed.lines.where((l) => l.direction == 'input'), isNotEmpty);
    final next = fixture.money.vatDeclarations.last;
    expect([for (final l in next.lines) if (l.direction == 'input' && l.isCorrection) l.vatCents], isEmpty);
  });
}
