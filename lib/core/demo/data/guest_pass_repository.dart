// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3308 — the Demo's guest passes, per space, as sell_guest_pass (0685)
// does them: the seller needs issueInvoices, the space's passes need
// manageServices; a sale writes a customer record of origin guest (no
// account, no subscription), books the place day by day, charges the pass
// and issues its own invoice to the guest, and takes the payment on that
// invoice when the money was taken at the desk. The same request id never
// sells twice. Nothing leaves the visitor's session: no money moves.
// #3829 — a revoked pass cancels its bookings not started yet, as
// revoke_guest_pass (0749) does; the same request id never acts twice.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/money/domain/guest_pass.dart';
import '../../../features/money/domain/invoice_payment.dart';
import '../../../features/money/domain/payment_method.dart';
import '../../../features/plan/domain/seat.dart';
import '../../../features/reservations/domain/reservation.dart';
import '../../../features/workspace/domain/member.dart';
import '../../codes/dk_code.dart';
import '../../codes/pg_code.dart';
import '../../text/collation.dart';
import '../demo_clock.dart';
import 'booking_right_reservations.dart';
import 'demo_money.dart';
import 'money/demo_invoice_payment.dart';
import 'reservation_repository.dart';
import 'workspace_repository.dart';

class FakeGuestPassRepository implements GuestPassRepository {
  FakeGuestPassRepository({
    required this.workspaceId,
    required this.currency,
    required this.reservations,
    required this.workspaces,
    required this.money,
    required this.now,
    required this.maySell,
    required this.mayPrice,
    required this.floorPlanSeats,
    this.floorOf = _noFloor,
    List<GuestPassOffer> offers = const [],
  }) : offerList = [...offers];

  final String workspaceId;
  final String currency;
  final FakeReservationRepository reservations;
  final FakeWorkspaceRepository workspaces;
  final DemoMoney money;
  final DateTime Function() now;
  final bool Function() maySell;
  final bool Function() mayPrice;
  final List<Seat> Function() floorPlanSeats;

  /// The floor a seat stands on and its place among the floors.
  final ({String name, int order}) Function(Seat seat) floorOf;

  /// A plan without floors: the seats by their name alone.
  static ({String name, int order}) _noFloor(Seat seat) => (name: '', order: 0);
  final List<GuestPassOffer> offerList;
  final Map<String, GuestPassSale> sales = {};

  /// #3829 — the request that revoked each pass, and what it cancelled.
  final Map<String, ({String requestId, int cancelled})> revocations = {};

  /// #3614 — the passes sold in this visit, the latest first.
  final List<GuestPassRecord> records = [];
  int _next = 1;

  @override
  Future<List<GuestPassOffer>> offers(String workspaceId) async =>
      [...offerList]..sort((a, b) => compareNames(a.name, b.name));

  /// #3614 — [sale] among the passes sold, first.
  void _keep(GuestPassSale sale, GuestPassOffer offer, GuestPassDraft draft) =>
      records.insert(
        0,
        GuestPassRecord(
          id: sale.passId,
          memberId: sale.memberId,
          offerId: offer.id,
          unit: offer.unit,
          units: sale.units,
          amountCents: sale.amountCents,
          startsAt: draft.startsAt,
          endsAt: draft.endsAt.add(Duration(days: draft.days - 1)),
          invoiceId: sale.invoiceId,
        ),
      );

  @override
  Future<List<GuestPassRecord>> passesSold(String workspaceId) async => [...records];

  @override
  Future<List<GuestPassPlace>> places(String workspaceId) async => [
    ...guestPassPlacesOf([
      for (final s in floorPlanSeats())
        switch (floorOf(s)) {
          final floor => (seatId: s.id, name: s.name, floor: floor.name, floorOrder: floor.order),
        },
    ]),
  ];

  @override
  Future<String> saveOffer(
    String workspaceId, {
    String? id,
    required String name,
    required GuestPassUnit unit,
    required int priceCents,
    String? vatRateId,
    bool active = true,
  }) async {
    if (!mayPrice()) {
      throw const PostgrestException(message: 'not allowed to edit the guest passes', code: PgCode.insufficientPrivilege);
    }
    final offer = GuestPassOffer(
      id: id ?? 'demo-pass-offer-${_next++}',
      name: name.trim(),
      unit: unit,
      priceCents: priceCents,
      vatRateId: vatRateId,
      active: active,
    );
    final i = offerList.indexWhere((o) => o.id == offer.id);
    if (id != null && i < 0) throw StateError('unknown guest pass');
    i < 0 ? offerList.add(offer) : offerList[i] = offer;
    return offer.id;
  }

  @override
  Future<GuestPassSale> sell(
    String workspaceId, {
    required GuestPassDraft draft,
    required Map<String, Object?> guest,
    required String requestId,
  }) async {
    final done = sales[requestId];
    if (done != null) {
      return GuestPassSale(
        passId: done.passId,
        memberId: done.memberId,
        reservationIds: done.reservationIds,
        units: done.units,
        amountCents: done.amountCents,
        invoiceId: done.invoiceId,
        paymentEventId: done.paymentEventId,
        replayed: true,
      );
    }
    if (!maySell()) {
      throw const PostgrestException(message: 'not allowed to sell a guest pass', code: PgCode.insufficientPrivilege);
    }
    final offer = offerList
        .where((o) => o.id == draft.offer?.id && o.active)
        .firstOrNull;
    if (offer == null) throw StateError('unknown guest pass');
    if (guestPassProblems(draft).isNotEmpty) throw StateError('invalid pass');
    final first = '${guest['first_name'] ?? ''}'.trim();
    final last = '${guest['last_name'] ?? ''}'.trim();
    final name = [first, last].where((s) => s.isNotEmpty).join(' ');
    if (name.isEmpty) throw StateError('a guest needs a name');

    final memberId = 'demo-guest-${sales.length + 1}';
    workspaces.otherMembers.add(
      Member(
        id: memberId,
        workspaceId: workspaceId,
        userId: '',
        isAdmin: false,
        isOwner: false,
        status: MemberStatus.active,
        subscriptionPct: 0,
        managedName: name,
        origin: MemberOrigin.guest,
        customerCapacity: '${guest['company'] ?? ''}'.trim().isEmpty ? 'consumer' : null,
        joinedAt: now(),
      ),
    );
    final bookings = <String>[];
    // the sale is its own right: its days are booked although booking for others is off
    if (reservations case final RightsCheckedReservationRepository desk) desk.passGuest = memberId;
    for (var d = 0; d < draft.days; d++) {
      final day = draft.day;
      await reservations.createFor(
        workspaceId: workspaceId,
        subjectMemberId: memberId,
        seatId: draft.seatId,
        startsAt: demoAt(day.year, day.month, day.day + d, 0, draft.startMinutes), // #4284: the space's own clock
        endsAt: demoAt(day.year, day.month, day.day + d, 0, draft.endMinutes),
      );
      bookings.add(reservations.reservations.last.id);
    }
    if (reservations case final RightsCheckedReservationRepository desk) desk.passGuest = null;
    final units = guestPassUnits(GuestPassDraft(
      offer: offer,
      seatId: draft.seatId,
      day: draft.day,
      startMinutes: draft.startMinutes,
      endMinutes: draft.endMinutes,
      days: draft.days,
    ));
    final amount = units * offer.priceCents;
    final period = yearMonth(draft.day.year, draft.day.month);
    String? invoiceId;
    String? paymentId;
    if (amount > 0) {
      final at = now();
      money.ledger.add(
        LedgerEntry(
          id: 'demo-guest-charge-${sales.length + 1}',
          memberId: memberId,
          kind: LedgerKind.charge,
          category: LedgerCategory.service,
          amountCents: amount,
          description: '${offer.name} × $units',
          period: period,
          createdAt: at,
          occurredOn: draft.day,
        ),
      );
      invoiceId = 'inv-guest-${money.nextInvoiceId++}';
      money.invoices.insert(
        0,
        Invoice(
          id: invoiceId,
          workspaceId: workspaceId,
          memberId: memberId,
          number: demoDrawNumber(money, 'invoice'), // #4880 the space's one series
          issuedAt: at,
          period: period,
          title: period,
          lines: [
            InvoiceLine(
              kind: 'service',
              label: '${offer.name} × $units',
              amountCents: amount,
              sells: 'service',
            ),
          ],
          totalCents: amount,
          currency: currency,
          memberName: name,
          memberAddress: '',
          workspaceName: '',
          workspaceAddress: '',
          issuerName: '',
          signature: 'g' * 64,
          legalSnapshot: money.standaloneInvoiceCommands.frozenFacts(workspaceId, memberId),
        ),
      );
      if (draft.paid) {
        // taken on the invoice, as the server takes it: the payment settles it, or names it while it waits
        await money.invoiceCommands.takeInvoicePayment(
          InvoicePaymentRequest(
            requestId: requestId,
            workspaceId: workspaceId,
            invoiceId: invoiceId,
            amountCents: amount,
            method: PaymentMethod.fromWire(draft.method) ?? PaymentMethod.other,
            note: offer.name,
          ),
        );
        paymentId = DemoInvoicePayments.eventIdOf(requestId);
      }
    }
    final sale = GuestPassSale(
      passId: 'demo-pass-${sales.length + 1}',
      memberId: memberId,
      reservationIds: bookings,
      units: units,
      amountCents: amount,
      invoiceId: invoiceId,
      paymentEventId: paymentId,
    );
    sales[requestId] = sale;
    _keep(sale, offer, draft);
    return sale;
  }

  @override
  Future<int> revoke(
    String workspaceId, {
    required String passId,
    required String requestId,
  }) async {
    if (!maySell()) {
      throw const PostgrestException(message: 'not allowed to revoke a guest pass', code: DkCode.dkn01);
    }
    final i = records.indexWhere((p) => p.id == passId);
    if (i < 0) throw StateError('unknown guest pass');
    final done = revocations[passId];
    if (done != null) {
      if (done.requestId == requestId) return done.cancelled;
      throw const PostgrestException(message: 'this guest pass is already revoked', code: DkCode.dkd01);
    }
    final sale = sales.values.firstWhere((s) => s.passId == passId);
    final at = now();
    var cancelled = 0;
    for (final id in sale.reservationIds) {
      final r = reservations.reservations.where((r) => r.id == id).firstOrNull;
      if (r == null || r.status != ReservationStatus.reserved || !r.startsAt.isAfter(at)) continue;
      await reservations.cancel(id);
      cancelled++;
    }
    final p = records[i];
    records[i] = GuestPassRecord(
      id: p.id,
      memberId: p.memberId,
      offerId: p.offerId,
      unit: p.unit,
      units: p.units,
      amountCents: p.amountCents,
      startsAt: p.startsAt,
      endsAt: p.endsAt,
      revokedAt: at,
      cancelledBookings: cancelled,
      invoiceId: p.invoiceId,
    );
    revocations[passId] = (requestId: requestId, cancelled: cancelled);
    return cancelled;
  }
}
