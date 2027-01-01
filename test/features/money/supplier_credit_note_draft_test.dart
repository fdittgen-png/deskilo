// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a new credit note of a supplier starts with, what each quantity comes to, and what the bill owes afterwards: forty bags
// ordered, five of them rejected and billed all the same.
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

ExactQuantity q(String text) => ExactQuantity.parse(text);

/// Forty bags at 18.50 plus 5.5 %, half of the VAT deductible.
const beans = PurchaseLine(
  lineNo: 1,
  description: 'Coffee beans',
  grossCents: 78070,
  netCents: 74000,
  taxCents: 4070,
  taxRatePercent: 5.5,
  recoverableTaxCents: 2035,
  recognitionKind: 'operating',
  serviceId: 'beans',
  quantity: 40,
  unit: 'bag',
);
const delivery = PurchaseLine(lineNo: 2, description: 'Delivery', grossCents: 1273, netCents: 1273, taxCents: 0, taxRatePercent: 0, recoverableTaxCents: 0);

/// The bill as the server answers it, with [notes].
PurchaseDetail bill(List<PurchaseLine> lines, {List<BillCreditNote> notes = const [], String currency = 'EUR'}) => PurchaseDetail(
  summary: PurchaseSummary.fromRow({
    'id': 'bill-1', 'kind': 'bill', 'state': 'approved', 'currency': currency, 'original_reference': 'F-1',
    'supplier': {'id': 'plume', 'name': 'Atelier Plume'}, 'supplier_id': 'plume', 'category_id': 'kitchen',
  }),
  revision: 2,
  lines: lines,
  sources: const [],
  creditNotes: notes,
);

/// A note that took [quantity] bags off, for [cents].
BillCreditNote note(String quantity, int cents, {bool applied = true, bool withdrawn = false}) => BillCreditNote(
  id: 'n',
  reference: 'N',
  grossCents: cents,
  applied: applied,
  withdrawn: withdrawn,
  lines: [(description: 'coffee beans ', quantity: q(quantity), unit: 'bag', grossCents: cents)],
);

/// The order of the beans, counted in [unit]: [accepted] kept of [charged] billed; [before] is what other bills and notes charge.
BillComparison order({String accepted = '35', String charged = '40', String before = '0', String unit = 'bag'}) => BillComparison(
  lines: [
    LineComparison(
      line: PurchaseOrderLine(
        lineNo: 1, description: 'Beans', quantity: 40, unitPriceCents: 1850, serviceId: 'beans', unit: unit, receivedQuantity: q(accepted)),
      returned: ExactQuantity.zero,
      billedBefore: q(before),
      proposed: q(charged),
      proposedNetCents: 74000,
    ),
  ],
);

List<String> starts(List<CreditableLine> lines) => [for (final l in lines) l.start.text];

void main() {
  group('what is preset', () {
    test('the bags billed beyond the accepted ones, and nothing of the other lines', () {
      final lines = creditableLinesOf(bill(const [beans, delivery]), match: order());
      expect(starts(lines), ['5', '0']);
      expect(lines.first.centsOf(lines.first.start), 9759);
    });

    test('a bill without an order starts with every line at nothing', () {
      expect(starts(creditableLinesOf(bill(const [beans, delivery]))), ['0', '0']);
    });

    test('an applied note is counted once: the comparison knows it, and it lowers what is left', () {
      final lines = creditableLinesOf(bill(const [beans], notes: [note('2', 3904)]), match: order(before: '-2'));
      expect(starts(lines), ['3']);
      expect((lines.single.left.text, lines.single.leftCents), ('38', 74166));
    });

    test('a draft note lowers the preset, not what may be typed; a withdrawn one lowers neither', () {
      final drafted = creditableLinesOf(bill(const [beans], notes: [note('5', 9759, applied: false)]), match: order()).single;
      expect((drafted.start.text, drafted.left.text), ('0', '40'));
      final withdrawn = creditableLinesOf(bill(const [beans], notes: [note('5', 9759, applied: false, withdrawn: true)]), match: order());
      expect(starts(withdrawn), ['5']);
    });

    test('an order counted in another unit is turned into the unit of the bill', () {
      ({int num, int den})? step(String from, String to) => from == 'box' && to == 'bag' ? (num: 10, den: 1) : null;
      final match = order(accepted: '3.5', charged: '4', unit: 'box');
      expect(starts(creditableLinesOf(bill(const [beans]), match: match, unitStep: step)), ['5']);
      expect(starts(creditableLinesOf(bill(const [beans]), match: match)), ['0'], reason: 'an unknown step presets nothing');
    });

    test('two lines of the bill for the same goods share what is beyond them', () {
      const three = PurchaseLine(lineNo: 1, description: 'Coffee beans', grossCents: 5855, serviceId: 'beans', quantity: 3, unit: 'bag');
      const rest = PurchaseLine(lineNo: 2, description: 'More beans', grossCents: 72215, serviceId: 'beans', quantity: 37, unit: 'bag');
      expect(starts(creditableLinesOf(bill(const [three, rest]), match: order())), ['3', '2']);
    });
  });

  group('what a quantity comes to', () {
    final line = creditableLinesOf(bill(const [beans])).single;

    test('five bags cost the price, the VAT and the share of the bill', () {
      final five = line.draftOf(q('5'));
      expect((five.grossCents, five.taxCents, five.recoverableTaxCents, five.taxRatePercent), (9759, 509, 255, 5.5));
      expect((five.item?.serviceId, five.chargedQuantity, five.chargedUnit, five.recognitionKind), ('beans', 5, 'bag', 'operating'));
    });

    test('the whole line gives the cents of the bill, also where its supplier rounded in a way of its own', () {
      const odd = PurchaseLine(
        lineNo: 1, description: 'Beans', grossCents: 1000, taxCents: 53, netCents: 947, taxRatePercent: 5.5, recoverableTaxCents: 53, quantity: 3, unit: 'bag');
      final whole = creditableLinesOf(bill(const [odd])).single.draftOf(q('3'));
      expect((whole.grossCents, whole.taxCents, whole.recoverableTaxCents), (1000, 53, 53));
    });

    test('several notes that take everything back give exactly the bill', () {
      const third = PurchaseLine(lineNo: 1, description: 'Coffee beans', grossCents: 1000, quantity: 3, unit: 'bag');
      final first = creditableLinesOf(bill(const [third])).single.centsOf(q('1'));
      final rest = creditableLinesOf(bill(const [third], notes: [note('1', first), note('1', first)])).single;
      expect((first, rest.left.text, rest.centsOf(rest.left)), (333, '1', 334));
    });

    test('a VAT nobody stated stays unstated', () {
      const unknown = PurchaseLine(lineNo: 1, description: 'Beans', grossCents: 1000, quantity: 2, unit: 'bag');
      final one = creditableLinesOf(bill(const [unknown])).single.draftOf(q('1'));
      expect((one.grossCents, one.taxCents, one.recoverableTaxCents), (500, null, null));
    });

    test('a line without a quantity takes an amount, and an earlier amount lowers what is left', () {
      const fee = PurchaseLine(lineNo: 1, description: 'Coffee beans', grossCents: 1200, taxCents: 200, netCents: 1000, taxRatePercent: 20, recoverableTaxCents: 200);
      const earlier = BillCreditNote(id: 'n', reference: 'N', grossCents: 300, applied: true);
      final whole = creditableLinesOf(bill(const [fee], notes: const [earlier])).single;
      expect((whole.byAmount, line.byAmount, whole.leftCents), (true, false, 1200));
      final half = whole.draftOfAmount(600);
      expect((half.grossCents, half.taxCents, half.recoverableTaxCents, half.chargedQuantity), (600, 100, 100, 1));
      final partly = BillCreditNote(id: 'n', reference: 'N', grossCents: 300, applied: true,
          lines: [(description: 'Coffee beans', quantity: q('1'), unit: '', grossCents: 300)]);
      expect(creditableLinesOf(bill(const [fee], notes: [partly])).single.leftCents, 900);
    });
  });

  group('a credit for the price alone', () {
    /// Five books at 13.00 plus 5.5 %.
    const books = PurchaseLine(
      lineNo: 1, description: 'Book', grossCents: 6858, netCents: 6500, taxCents: 358, taxRatePercent: 5.5, recoverableTaxCents: 358,
      recognitionKind: 'stock', serviceId: 'book', quantity: 5, unit: 'piece');
    BillCreditNote price(int net, int gross, {bool applied = true}) => BillCreditNote(
      id: 'n', reference: 'N', grossCents: gross, applied: applied,
      prices: [(description: 'Book', unit: 'piece', netCents: net, grossCents: gross)]);
    // the order at 12.00, the bill less [credited] of its price
    BillComparison order({int credited = 0, String accepted = '5'}) => BillComparison(
      lines: [
        LineComparison(
          line: PurchaseOrderLine(
            lineNo: 1, description: 'Book', quantity: 5, unitPriceCents: 1200, serviceId: 'book', unit: 'piece', receivedQuantity: q(accepted)),
          returned: ExactQuantity.zero, billedBefore: ExactQuantity.zero, proposed: q('5'), proposedNetCents: 6500 - credited),
      ],
    );

    test('5.00 before VAT come to 5.28, and the line says that no goods go with it', () {
      final line = creditableLinesOf(bill(const [books])).single;
      final five = line.draftOfPrice(500);
      expect((five.grossCents, five.taxCents, five.recoverableTaxCents, five.taxRatePercent), (528, 28, 28, 5.5));
      expect(five.toJson(), {
        'description': 'Book', 'gross_cents': 528, 'net_cents': 500, 'tax_cents': 28, 'tax_rate_percent': 5.5, 'recoverable_tax_cents': 28,
        'recognition_kind': 'stock', 'service_id': 'book', 'unit': 'piece', 'price_only': true,
      });
      expect((five.toLine(1).quantity, five.toLine(1).priceOnly), (0, true));
    });

    test('a credit of goods still names its quantity and nothing of a price', () {
      final json = creditableLinesOf(bill(const [books])).single.draftOf(q('2')).toJson();
      expect((json['quantity'], json.containsKey('price_only')), (2.0, false));
    });

    test('an earlier credit of the price lowers the amount that is left, and not the pieces', () {
      final line = creditableLinesOf(bill(const [books], notes: [price(500, 528)])).single;
      expect((line.left.text, line.leftNetCents, line.leftCents), ('5', 6000, 6330));
      expect(line.centsOf(q('1')), 1266, reason: 'a book that goes back now is credited at the price it has after the note');
      expect(line.centsOf(q('5')), 6330);
    });

    test('all that is left gives exactly the cents left', () {
      final line = creditableLinesOf(bill(const [books], notes: [price(333, 351), price(333, 351)])).single;
      final rest = line.draftOfPrice(line.leftNetCents);
      expect((rest.grossCents, rest.taxCents), (6156, 6156 - line.leftNetCents));
    });

    test('goods and price taken back before both lower what is left', () {
      final two = BillCreditNote(id: 'm', reference: 'M', grossCents: 2743, applied: true,
          lines: [(description: 'Book', quantity: q('2'), unit: 'piece', grossCents: 2743)]);
      final line = creditableLinesOf(bill(const [books], notes: [two, price(300, 317)])).single;
      expect((line.left.text, line.leftCents, line.leftNetCents), ('3', 6858 - 2743 - 317, 3600));
    });

    test('the price above the order is preset where every piece was accepted, less what a draft already takes', () {
      final open = creditableLinesOf(bill(const [books]), match: order()).single;
      expect((open.start.text, open.startNetCents), ('0', 500));
      final drafted = creditableLinesOf(bill(const [books], notes: [price(200, 211, applied: false)]), match: order()).single;
      expect(drafted.startNetCents, 300);
      final done = creditableLinesOf(bill(const [books], notes: [price(500, 528)]), match: order(credited: 500)).single;
      expect(done.startNetCents, 0);
    });

    test('where pieces were billed that never came, the pieces are preset and no price', () {
      final line = creditableLinesOf(bill(const [books]), match: order(accepted: '4')).single;
      expect((line.start.text, line.startNetCents), ('1', 0));
    });

    test('a VAT nobody stated stays unstated, and the amount is taken as it is', () {
      const unknown = PurchaseLine(lineNo: 1, description: 'Beans', grossCents: 1000, quantity: 2, unit: 'bag');
      final line = creditableLinesOf(bill(const [unknown])).single;
      expect((line.leftNetCents, line.draftOfPrice(300).grossCents, line.draftOfPrice(300).taxCents), (1000, 300, null));
    });

    test('a bill reads which of its credits are for the price', () {
      final read = BillCreditNote.fromJson({
        'id': 'n', 'reference': 'N', 'state': 'approved', 'gross_cents': 3271,
        'lines': [
          {'description': 'Book', 'quantity': 2, 'unit': 'piece', 'gross_cents': 2743, 'net_cents': 2600, 'price_only': false},
          {'description': 'Book', 'quantity': 0, 'unit': 'piece', 'gross_cents': 528, 'net_cents': 500, 'price_only': true},
        ],
      });
      expect(read.lines.single.quantity.text, '2');
      expect(read.prices.single, (description: 'Book', unit: 'piece', netCents: 500, grossCents: 528));
    });
  });

  test('a note settles the bill first, and the supplier owes the rest', () {
    expect(afterCreditNote(billLeftCents: 79343, noteCents: 9759), (billOwesCents: 69584, supplierOwesCents: 0));
    expect(afterCreditNote(billLeftCents: 0, noteCents: 9759), (billOwesCents: 0, supplierOwesCents: 9759));
    expect(afterCreditNote(billLeftCents: 5000, noteCents: 9759), (billOwesCents: 0, supplierOwesCents: 4759));
  });

  test('the draft is a credit note that names its bill, with the supplier, the currency and the category of it', () {
    final payload = SupplierCreditNoteDraft.forBill(bill(const [beans], currency: 'CHF'),
        lines: [creditableLinesOf(bill(const [beans])).single.draftOf(q('5'))], reference: 'NC-1', date: DateTime(2026, 6, 9), businessCurrency: 'EUR').toPayload();
    expect(payload..remove('lines'), {
      'kind': 'credit_note', 'original_document_id': 'bill-1', 'supplier_id': 'plume', 'original_reference': 'NC-1',
      'original_date': '2026-06-09', 'currency': 'CHF', 'category_id': 'kitchen',
    });
  });

  test('a bill reads its notes and who may apply one; a note reads its bill', () {
    final read = PurchaseDetail.fromJson({
      'id': 'bill-1', 'kind': 'bill', 'state': 'approved', 'revision': 2, 'currency': 'EUR', 'lines': <Object?>[], 'sources': <Object?>[], 'obligations': <Object?>[],
      'credit_notes': [
        {'id': 'n-1', 'reference': 'N-1', 'date': '2026-06-08', 'state': 'draft', 'gross_cents': 3904,
          'lines': [{'description': 'Coffee beans', 'quantity': 2, 'unit': 'bag', 'gross_cents': 3904}]},
      ],
      'credit_note_rule': {'decides': true, 'any_amount': false, 'below_cents': 10000, 'who': ['Bo'], 'more': 0},
    });
    final listed = read.creditNotes.single;
    expect((listed.id, listed.applied, listed.withdrawn, listed.lines.single.quantity.text), ('n-1', false, false, '2'));
    final rule = read.creditNoteRule!;
    expect((rule.mayApply(9999), rule.mayApply(10000)), (true, false), reason: 'the limit itself needs a second person');
    expect(const CreditNoteRule(decides: false, anyAmount: true).mayApply(1), isFalse);
    final draft = PurchaseDetail.fromJson({
      'id': 'n-1', 'kind': 'credit_note', 'state': 'draft', 'revision': 0, 'currency': 'EUR', 'lines': <Object?>[], 'sources': <Object?>[], 'obligations': <Object?>[],
      'original_document_id': 'bill-1', 'original_document': {'id': 'bill-1', 'reference': 'F-1', 'date': '2026-06-01'},
    });
    expect((draft.originalDocumentId, draft.correctedBill?.reference, draft.correctedBill?.date), ('bill-1', 'F-1', DateTime(2026, 6)));
  });
}
