// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo says of a rental's charge what the server says: it waits for an invoice, an invoice takes it, voiding the invoice
// frees it, and a rental cancelled while invoiced stays on its invoice until a credit note takes the line back.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/money/demo_member_statement.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_rentals.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/features/money/domain/bill_sections.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/reservations/domain/reservation_refusal.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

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
  Future<RentalOnInvoice?> invoiced() async => (await charges.onInvoice(_space, reservationIds: [booking])).firstOrNull;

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

  test('an invoice of its month asks for it already: it is not offered a second time', () async {
    final month = _invoice('month', 'another-charge', 7000).copyWith(
      kind: InvoiceKind.full,
      period: '${f.seededAt.year + 1}-06',
      issuedAt: DateTime.utc(f.seededAt.year + 1, 7),
    );
    f.money.invoices.add(month);
    expect(await waiting(), isNull);

    f.money.invoices
      ..remove(month)
      ..add(month.copyWith(period: '${f.seededAt.year + 1}-05'));
    expect((await waiting())?.chargeId, open.chargeId, reason: 'another month');
  });

  test('the desk leaves the place and the times of a rental as they were rented', () async {
    final bookings = f.spaceReservations.at(DemoSpaceKey.home);
    final rented = bookings.reservations.singleWhere((r) => r.id == booking);
    await expectLater(
      bookings.updateTimes(booking, startsAt: rented.startsAt, endsAt: rented.endsAt.add(const Duration(hours: 1))),
      throwsA(isA<ReservationRefused>().having((e) => e.refusal.code, 'code', DkCode.dkk46)),
    );
  });

  test('a draft line of a rental says what the charge says, and issuing it puts the charge on the invoice', () async {
    final commands = f.space(DemoSpaceKey.home).money.standaloneInvoiceCommands;
    final day = commands.today;
    StandaloneDraft draft(String subject, {int lines = 1}) => StandaloneDraft(
      subjectMemberId: subject,
      serviceDate: day,
      dueOn: day.add(const Duration(days: 30)),
      lines: [
        for (var i = 0; i < lines; i++)
          StandaloneLine(
            description: 'ignored', quantity: '9', unitCode: 'day', unitLabel: '', unitPrice: '1',
            reservationChargeId: open.chargeId,
          ),
      ],
    );
    Matcher refused(String code, String detail) => throwsA(
      isA<PostgrestException>()
          .having((e) => e.code, 'code', code)
          .having((e) => '${e.details}', 'details', contains(detail)),
    );
    Future<StandaloneSaved> save(StandaloneDraft d) => commands.saveDraft(workspaceId: _space, draft: d);

    await expectLater(save(draft('someone-else')), refused(DkCode.dki01, 'line_1_rental'));
    await expectLater(save(draft(_customer, lines: 2)), refused(DkCode.dki01, 'line_2_rental_twice'));
    final saved = await save(draft(_customer));
    final line = saved.lines.single;
    expect((line.quantity, line.unitCode, line.unEceCode, line.unitPrice, line.grossPrice), ('2', 'hour', 'HUR', '35.00', true));
    // June in Paris is two hours ahead of UTC
    expect((line.textFacts!['values']! as Map)['from'], endsWith('T10:00'));

    final issued = await commands.issue(
      workspaceId: _space, draftId: saved.draftId, revision: saved.revision, requestId: 'rental-1',
    );
    final on = (await invoiced())!;
    expect((on.invoiceId, on.amountCents), (issued.invoiceId, 7000));
    expect(await waiting(), isNull);
    await expectLater(save(draft(_customer)), refused(DkCode.dki04, issued.number!));
  });

  test('a draft whose rental was cancelled since names its line', () async {
    final commands = f.space(DemoSpaceKey.home).money.standaloneInvoiceCommands;
    final saved = await commands.saveDraft(
      workspaceId: _space,
      draft: StandaloneDraft(
        subjectMemberId: _customer,
        serviceDate: commands.today,
        dueOn: commands.today,
        lines: [
          StandaloneLine(
            description: '', quantity: '', unitCode: '', unitLabel: '', unitPrice: '', reservationChargeId: open.chargeId,
          ),
        ],
      ),
    );
    await f.reservations.cancel(booking);
    final preview = await commands.preview(workspaceId: _space, draftId: saved.draftId, revision: saved.revision);
    expect(preview.missing, contains('line_1_rental_cancelled'));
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

  test('the month of a customer who became a member leaves an invoiced rental out, and counts it after a void', () async {
    final money = f.money;
    final month = '${f.seededAt.year + 1}-06';
    // the reads of a member's month; the server asks nothing about who the person was when the place was rented
    int lines() => money.invoiceQueries
        .derivedLines(_customer, month)
        .where((l) => l.kind == LedgerCategory.service.name)
        .fold(0, (sum, l) => sum + l.amountCents);
    Statement statement() =>
        demoMemberStatement(money, money.accountQueries.statementSource!, _customer, month);
    // what the month asks besides its plan
    int balance() => statement().balanceCents + statement().feeCents + statement().overageCents;
    Future<LedgerEntry> rental() async =>
        (await money.accountQueries.fetchLedger(_customer)).singleWhere((e) => e.id == open.chargeId);

    expect((lines(), balance()), (7000, -7000));
    expect(money.derivedLines(_customer, month).where((l) => l.kind == LedgerCategory.service.name).map((l) => l.sells), ['service']);
    expect((await rental()).ownInvoiceNumber, isNull);

    money.invoices.add(_invoice('1', open.chargeId, 7000));
    expect((lines(), balance()), (0, 0));
    final shown = await rental();
    expect((shown.period, shown.amountCents, shown.ownInvoiceNumber), (month, 7000, 'F-1'));
    BillSections sections(List<LedgerEntry> ledger) => buildBillSections(
      period: month, memberId: _customer, ledger: ledger, pendingEvents: const [], nowPeriod: month,
    );
    final apart = sections(await money.accountQueries.fetchLedger(_customer));
    expect((apart.servicesTotalCents, apart.invoicedEntries.single.id), (0, open.chargeId));

    money.invoices
      ..removeWhere((i) => i.id == '1')
      ..add(_invoice('1', open.chargeId, 7000, voidedAt: DateTime.utc(2026, 12, 24)));
    expect((lines(), balance()), (7000, -7000));
    final again = sections(await money.accountQueries.fetchLedger(_customer));
    expect((again.servicesTotalCents, again.invoicedEntries.length), (7000, 0));
    expect((await waiting())?.chargeId, open.chargeId, reason: 'it can be invoiced by itself again');
  });

  test('a rental cancelled before any invoice is in no month', () async {
    await f.reservations.cancel(booking);
    final ledger = await f.money.accountQueries.fetchLedger(_customer);
    expect(ledger.where((e) => e.id == open.chargeId), isEmpty);
  });
}
