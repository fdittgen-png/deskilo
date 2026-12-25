// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3292 — the purchases the rest of the Demo already points at. The lease's
// rent occurrences were matched to bills `demo-bill-rent-<k>` and the
// equipment register to purchases `demo-purchase-machine`, `-printer` and
// `-ladder`, none of which the space held: opening one answered "unknown
// purchase". They are seeded here from the same rules as their referrers —
// one approved rent bill of the lessor a month from the lease's start to last
// month (last month's already indexed), paid on its due day, and the three
// equipment bills, approved and paid — so every reference resolves and the
// books post what the lease and the register show.
//
// #3794 — each line is classified as the space would classify it: the
// equipment the register holds is an asset, the rest an operating cost.
// The lessor's bills carry the service charge advance as their second line
// (matched to the lease's second term), the studio's lessor bills each month
// of the rental, and this month's meeting-room screen is capitalised. The telephone's
// three matched months have their bills as well.
//
// #4367 -- the oat milk the shop bought on its Saturday and paid in cash out of the front counter's drawer
// (demo_till_saturday.dart's paid-out names the bill): an approved bill of the coffee supplier, paid the same day.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../time/calendar_days.dart';
import '../data/demo_till_saturday.dart';
import '../data/purchase_repository.dart';
import 'demo_lease_seed.dart';
import 'demo_room_seed.dart';
import 'purchasing/demo_purchase_documents.dart' show demoSupplierDateOf;
import 'purchasing/demo_purchasing_domain.dart'; // #4404 the purchases through the Demo's door

/// The month the Demo's equipment came into use: the last March not after
/// [now] (#3292 — never a date ahead of the Demo).
DateTime demoEquipmentInUseOn(DateTime now) =>
    DateTime(now.month >= 3 ? now.year : now.year - 1, 3);

PurchaseLine _line(
  int no,
  String what,
  int gross,
  double rate, {
  String kind = 'operating',
}) {
  final split = vatSplit(gross, rate);
  return PurchaseLine(
    lineNo: no,
    description: what,
    grossCents: gross,
    netCents: split.netCents,
    taxCents: split.vatCents,
    taxRatePercent: rate,
    recoverableTaxCents: split.vatCents,
    recognitionKind: kind,
  );
}

/// An approved bill, paid in full by transfer on [paidOn].
void _paidBill(
  FakePurchaseRepository purchases, {
  required String id,
  required String reference,
  required DateTime received,
  required DateTime paidOn,
  required List<PurchaseLine> lines,
  String? supplierId,
  required String supplierName,
}) {
  final gross = lines.fold(0, (int n, l) => n + l.grossCents);
  final summary = PurchaseSummary(
    id: id,
    supplierId: supplierId,
    kind: PurchaseKind.bill,
    state: PurchaseState.approved,
    category: lines.first.description,
    reference: reference,
    currency: 'EUR',
    grossCents: gross, originalDate: demoSupplierDateOf(received), // #4819 its supplier's date: the billing lag
    receivedOn: received,
  );
  purchases
    ..add(
      PurchaseDetail(
        summary: summary,
        revision: 1,
        lines: lines,
        sources: const [],
        supplierName: supplierName,
        dueOn: paidOn,
      ),
    )
    ..payables.add(
      PayableRow(
        obligation: PurchaseObligation(
          id: 'demo-payable-$id',
          purchaseId: id,
          creditorKind: CreditorKind.supplier,
          creditorId: supplierId ?? '',
          creditorName: supplierName,
          amountCents: gross,
          currency: 'EUR',
          paidCents: gross,
          appliedCents: 0,
          remainingCents: 0,
          allocations: [
            SettlementAllocation(
              id: 'demo-allocation-$id',
              isReversal: false,
              amountCents: gross,
              method: 'bank_transfer',
              reference: reference,
              paidOn: paidOn,
            ),
          ],
        ),
        purchase: summary,
      ),
    );
}

/// Seeds the lessor's past rent bills and the equipment bills on [purchases].
void seedDemoPurchaseHistory(FakePurchaseRepository purchases, DateTime now) {
  // The lease's own calendar (demo_lease_seed.dart): from July of last year.
  final starts = DateTime(now.year - 1, 7);
  final months = (now.year - starts.year) * 12 + now.month - starts.month + 1;
  for (var k = 0; k < months - 1; k++) {
    final due = DateTime(starts.year, starts.month + k);
    // Last month's bill already carries the July indexation.
    final indexed = k == months - 2;
    _paidBill(
      purchases,
      id: 'demo-bill-rent-$k',
      reference: 'LOY-${yearMonth(due.year, due.month)}',
      received: addCalendarDays(due, -5),
      paidOn: due,
      lines: [
        _line(1, 'Rent of the premises', indexed ? 225000 : 222000, 20),
        _line(2, 'Service charge advance', demoServiceChargeCents, 20),
      ],
      supplierId: 'demo-supplier-landlord',
      supplierName: 'SCI Les Remparts',
    );
  }
  _seedStudioBills(purchases, now);
  _seedPhoneBills(purchases, now);
  final inUse = demoEquipmentInUseOn(now);
  final today = DateTime(now.year, now.month, now.day);
  // The register states the machine at 1,200.00 net, its VAT recovered.
  _paidBill(
    purchases,
    id: 'demo-purchase-machine',
    reference: 'CM-2026-014',
    received: addCalendarDays(inUse, -9),
    paidOn: addCalendarDays(inUse, -2),
    lines: [_line(1, 'Espresso machine, kitchen', 144000, 20, kind: 'asset')],
    supplierName: 'Café du Midi',
  );
  _paidBill(
    purchases,
    id: 'demo-purchase-printer',
    reference: 'BP-8841',
    received: addCalendarDays(today, -20),
    paidOn: addCalendarDays(today, -12),
    lines: [_line(1, 'Colour printer, reception', 57600, 20, kind: 'asset')],
    supplierName: 'Bureau Plus',
  );
  _paidBill(
    purchases,
    id: 'demo-purchase-ladder',
    reference: 'BP-3320',
    received: addCalendarDays(today, -10),
    paidOn: addCalendarDays(today, -3),
    lines: [
      _line(1, 'Light bulbs', 2400, 20),
      _line(2, 'Folding ladder', 18900, 20, kind: 'asset'),
    ],
    supplierName: 'Bricolage Pézenas',
  );
  // The register states the screen at 900.00 net, capitalised and in use
  // from the first of this month (demo_asset_seed.dart).
  final first = demoScreenInUseOn(now);
  _paidBill(
    purchases,
    id: 'demo-purchase-screen',
    reference: 'BP-9107',
    received: first,
    paidOn: first,
    lines: [_line(1, 'Screen, meeting room', 108000, 20, kind: 'asset')],
    supplierName: 'Bureau Plus',
  );
  _seedSaturdayMilk(purchases, now);
}

/// The telephone's bills of the months its contract shows as matched (demo_lease_seed.dart), each debited on its due day.
void _seedPhoneBills(FakePurchaseRepository purchases, DateTime now) {
  for (var k = 1; k <= demoPhoneMatchedMonths; k++) {
    final due = DateTime(now.year, now.month - k);
    _paidBill(
      purchases,
      id: 'demo-bill-phone-$k',
      reference: demoPhoneBillReference(due),
      received: addCalendarDays(due, -5),
      paidOn: due,
      lines: [_line(1, 'Internet and phone, month', demoPhoneContractCents, 20)],
      supplierId: 'demo-supplier-telecom',
      supplierName: 'Opale Télécom',
    );
  }
}

void _seedSaturdayMilk(FakePurchaseRepository purchases, DateTime now) {
  final day = demoSaturdayBefore(now);
  final saturday = DateTime(day.year, day.month, day.day);
  final lines = [_line(1, 'Oat milk, 6 l', 1240, 5.5)];
  final summary = PurchaseSummary(
    id: kDemoSaturdayMilkBill,
    supplierId: 'demo-supplier-coffee',
    kind: PurchaseKind.bill,
    state: PurchaseState.draft,
    category: lines.first.description,
    reference: 'TM-${day.day}${day.month}',
    currency: 'EUR',
    grossCents: 1240,
    receivedOn: saturday,
  );
  final bill = PurchaseDetail(
    summary: summary,
    revision: 1,
    lines: lines,
    sources: const [],
    supplierName: 'Torréfacteur du Midi',
    dueOn: saturday,
  );
  purchases.addApprovedBill(
    bill,
    'demo-supplier-coffee',
    payments: [
      SettlementAllocation(
        id: 'demo-sup-alloc-milk-saturday',
        isReversal: false,
        amountCents: 1240,
        method: 'cash',
        reference: 'Front counter, paid out',
        paidOn: saturday,
      ),
    ],
  );
}

/// The day the meeting-room screen came into use: the first of this month.
DateTime demoScreenInUseOn(DateTime now) => DateTime(now.year, now.month);

/// The studio's lessor bills each month of the rental before this one, five
/// days before it falls due, paid on its due day (demo_room_seed.dart).
void _seedStudioBills(FakePurchaseRepository purchases, DateTime now) {
  for (var month = 1; month < now.month; month++) {
    final due = DateTime(now.year, month);
    _paidBill(
      purchases,
      id: 'demo-bill-studio-$month',
      reference: 'IM-${yearMonth(due.year, due.month)}',
      received: addCalendarDays(due, -5),
      paidOn: due,
      lines: [_line(1, 'Studio rental, annex', demoStudioRentCents, 20)],
      supplierId: 'demo-supplier-immo',
      supplierName: 'Immobilière du Midi',
    );
  }
}
