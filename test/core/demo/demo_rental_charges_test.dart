// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo says of a rental's charge what the server says: it waits for an invoice, an invoice takes it, voiding the invoice
// frees it, and a rental cancelled while invoiced stays on its invoice until a credit note takes the line back.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_rentals.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

const _customer = 'demo-customer-lumi';
final _space = DemoSpaceKey.home.id;

/// An invoice of the customer with the one line that bills [chargeId]; a credit of [creditOf]'s line when named.
Invoice _invoice(String id, String chargeId, int cents, {String? creditOf, DateTime? voidedAt}) => Invoice(
  id: id,
  workspaceId: _space,
  memberId: _customer,
  number: 'F-$id',
  issuedAt: DateTime.utc(2026, 12, 23),
  title: '2026-12-23',
  lines: [
    invoiceLineFromSnapshot({
      'kind': 'service',
      'label': 'Studio',
      'quantity': 1,
      'amount_cents': cents,
      'vat_percent': 20,
      'commercial': {
        'version': 1,
        'line_id': 'line-$id',
        if (creditOf == null) 'reservation_charge_id': chargeId else 'credits_line_id': 'line-$creditOf',
        'quantity': '1',
        'unit': {'code': 'hour', 'un_ece_code': 'HUR', 'label': 'hour'},
        'unit_price': {'amount': '1.00', 'currency': 'EUR', 'basis': 'gross', 'base_quantity': '1'},
        'supply': 'property',
        'tax_facts': <String, Object?>{},
        'amounts': {
          'currency': 'EUR',
          'net_minor': '$cents',
          'tax_minor': '0',
          'gross_minor': '$cents',
          'rule': 'half_up_per_line',
        },
      },
    }),
  ],
  totalCents: cents,
  currency: 'EUR',
  memberName: 'Atelier Lumi',
  memberAddress: '',
  workspaceName: 'DesKilo',
  workspaceAddress: '',
  issuerName: '',
  signature: '',
  creditOfInvoiceId: creditOf,
  voidedAt: voidedAt,
);

void main() {
  late DemoFixture f;
  late RentalChargeRepository charges;
  late String booking;
  late RentalToInvoice open;

  /// The rental under test among those that wait for an invoice, or null.
  Future<RentalToInvoice?> waiting() async =>
      (await charges.toInvoice(_space)).where((c) => c.reservationId == booking).firstOrNull;

  /// What the read of the one booking says of its invoice, or null.
  Future<RentalOnInvoice?> invoiced() async => (await charges.onInvoice(_space, reservationId: booking)).firstOrNull;

  setUp(() async {
    f = DemoFixture.build();
    charges = demoRentalCharges(f, DemoSpaceKey.home);
    final rentals = demoSpaceRentals(f, DemoSpaceKey.home);
    // the Demo's own prices and rentals are laid down in the background
    for (var i = 0; i < 20 && rentals.rentals.length < 4; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    final day = DateTime.utc(f.seededAt.year + 1, 6, 2);
    final rented = await rentals.rent(_space, (
      requestId: 'under-test',
      customerId: _customer,
      place: (kind: RentalPlaceKind.office, id: DemoSpace.studio),
      startsAt: day.add(const Duration(hours: 8)),
      endsAt: day.add(const Duration(hours: 10)),
      unit: PriceUnit.hour,
      units: null,
    ));
    booking = rented.reservationId;
    open = (await waiting())!;
  });

  test('a rental waits for an invoice of its own customer, with what it was charged', () async {
    expect((open.unit, open.units, open.unitFeeCents, open.amountCents), (PriceUnit.hour, 2, 3500, 7000));
    expect(open.customer, isNotEmpty);
    expect(open.place, isNotEmpty);
    expect(await invoiced(), isNull);
    expect(await charges.toInvoice(_space, memberId: 'someone-else'), isEmpty);
    expect((await charges.toInvoice(_space, memberId: _customer)).map((c) => c.chargeId), contains(open.chargeId));
  });

  test('an invoice takes it, and voiding that invoice frees it again', () async {
    f.money.invoices.add(_invoice('1', open.chargeId, 7000));
    expect(await waiting(), isNull);
    final on = (await invoiced())!;
    expect((on.invoiceId, on.invoiceNumber, on.lineId), ('1', 'F-1', 'line-1'));
    expect((on.cancelled, on.credited, on.awaitsCredit), (false, false, false));

    f.money.invoices
      ..removeWhere((i) => i.id == '1')
      ..add(_invoice('1', open.chargeId, 7000, voidedAt: DateTime.utc(2026, 12, 24)));
    expect(await invoiced(), isNull);
    expect((await waiting())?.chargeId, open.chargeId);
  });

  test('cancelled while invoiced, it awaits its credit until the whole line is credited', () async {
    f.money.invoices.add(_invoice('1', open.chargeId, 7000));
    await f.reservations.cancel(booking);
    expect((await invoiced())!.awaitsCredit, isTrue);

    f.money.invoices.add(_invoice('2', open.chargeId, -3000, creditOf: '1'));
    expect((await invoiced())!.awaitsCredit, isTrue, reason: 'a part of the line is still owed');
    f.money.invoices.add(_invoice('3', open.chargeId, -4000, creditOf: '1'));
    expect((await invoiced())!.credited, isTrue);
    expect((await invoiced())!.awaitsCredit, isFalse);
  });

  test('a rental cancelled before any invoice is offered to none', () async {
    await f.reservations.cancel(booking);
    expect(await waiting(), isNull);
    expect(await invoiced(), isNull);
  });

  test('a rental cancelled while invoiced is not offered again once the invoice is voided', () async {
    await f.reservations.cancel(booking);
    f.money.invoices.add(_invoice('1', open.chargeId, 7000, voidedAt: DateTime.utc(2026, 12, 24)));
    expect(await waiting(), isNull);
    expect(await invoiced(), isNull);
  });
}
