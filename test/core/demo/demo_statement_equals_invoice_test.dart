// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's twin of supabase/tests/database/1454_statement_equals_invoice.sql: the statement and the invoice lines of a
// month charge the same with a deal, a discount or a package.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/accessory_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/money/demo_member_statement.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/fee_band.dart';
import 'package:deskilo/features/money/domain/price_negotiation.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _member = 'member-1';

/// A month of the Demo with one band (200.00, 8.00 a unit), a screen for 5.00 on seat-x and no other money.
class _Month {
  _Month() {
    f = DemoFixture.build(now: DateTime(2027, 3, 15, 10));
    money = DemoMoney(clock: () => DateTime(2027, 3, 15, 10));
    money.feeBands
      ..clear()
      ..add(const FeeBand(id: 'b', workspaceId: 'ws-1', fromPct: 0, toPct: 100, feeCents: 20000, overageFeeCents: 800));
    money
      ..ledger.clear()
      ..negotiations.clear()
      ..statements.clear();
    accessories.seedSmallCatalog();
    final screen = accessories.accessories.first.copyWith(supplementCents: 500);
    accessories.accessories.first = screen;
    accessories.seatAccessories['seat-x'] = {screen.id};
    money.accountQueries.statementSource =
        demoStatementSource(f.workspaces, bookings, 'ws-1', actor: () => _member, accessories: accessories);
  }

  late final DemoFixture f;
  late final DemoMoney money;
  final bookings = FakeReservationRepository()..reservations.clear();
  final accessories = FakeAccessoryRepository();

  /// Uses [n] half-days beyond the plan of March, a morning or an afternoon each.
  void over(int n) {
    final plan = demoMemberStatement(money, money.accountQueries.statementSource!, _member, '2027-03').includedHalfDays;
    for (var i = 0; i < plan + n; i++) {
      book('b$i', 'seat-y', DateTime.utc(2027, 3, 1 + i ~/ 2, i.isEven ? 8 : 14));
    }
  }

  void book(String id, String seat, DateTime at) => bookings.reservations.add(Reservation(
        id: id, workspaceId: 'ws-1', memberId: _member, seatId: seat, startsAt: at,
        endsAt: at.add(const Duration(hours: 2)), status: ReservationStatus.completed));

  /// A deal in force since 2020.
  void running({int fee = 16000, double? discount}) => money.negotiations[_member] = PriceNegotiation(
        defaultFeeCents: 20000,
        defaultOverageFeeCents: 800,
        active: NegotiationDeal(feeCents: fee, discountPercent: discount, validFrom: DateTime(2020), status: 'active'),
      );

  /// Proposes a deal and confirms it.
  Future<void> confirm(int fee, {DateTime? from}) async {
    await money.commercialTerms.proposePriceNegotiation(memberId: _member, feeCents: fee, validFrom: from);
    endDemoDeal(
      WorkspaceEvent(id: 'e', workspaceId: 'ws-1', type: EventType.priceNegotiation, action: EventAction.submitted,
          actorMemberId: 'member-2', subjectMemberId: _member, payload: const {}, status: EventStatus.pending, createdAt: DateTime(2027, 3, 15)),
      money,
      accepted: true,
    );
  }

  /// The total of the statement and of the invoice lines of [period].
  Future<(int, int)> both(String period) async => (
        -demoMemberStatement(money, money.accountQueries.statementSource!, _member, period).balanceCents,
        (await money.invoiceQueries.previewInvoice(workspaceId: 'ws-1', memberId: _member, period: period)).totalCents,
      );
}

void main() {
  test('a deal with 20 % off: the screen for 5.00 costs 4.00 on both', () async {
    final m = _Month()
      ..running(discount: 20)
      ..book('s', 'seat-x', DateTime.utc(2027, 3, 2, 8));
    expect(await m.both('2027-03'), (16400, 16400));
  });

  test('a whole day with the screen costs it for both half-days, on both', () async {
    final m = _Month()
      ..bookings.reservations.add(Reservation(
        id: 'whole', workspaceId: 'ws-1', memberId: _member, seatId: 'seat-x', status: ReservationStatus.completed,
        startsAt: DateTime.utc(2027, 3, 2, 8), endsAt: DateTime.utc(2027, 3, 2, 17)));
    expect(m.money.accountQueries.statementSource!.usedHalfDays(_member, '2027-03'), 2);
    expect(await m.both('2027-03'), (21000, 21000));
  });

  test('a package bought and used up is charged once; what goes beyond it is charged', () async {
    final m = _Month();
    final package = m.money.packages.firstWhere((p) => p.workspaceId == 'ws-1');
    m.over(6);
    await m.money.accountCommands.buyPackage('ws-1', package.id);
    final beyond = 6 - package.days * 2 > 0 ? 6 - package.days * 2 : 0;
    final total = 20000 + package.priceCents + beyond * 800;
    expect(await m.both('2027-03'), (total, total));
  });

  test('a package without a price is refused: no days, no charge', () async {
    final m = _Month();
    final package = m.money.packages.firstWhere((p) => p.workspaceId == 'ws-1').copyWith(id: 'free', priceCents: 0);
    m.money.packages.add(package);
    await expectLater(
      m.money.accountCommands.buyPackage('ws-1', package.id),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkg11)),
    );
    expect(m.money.useCatalogue.paidHalfDays(_member, '2027-03'), 0);
    expect(m.money.ledger.where((e) => e.amountCents == 0), isEmpty);
    expect(await m.both('2027-03'), (20000, 20000));
  });

  test('half-days that were only approved are charged as use', () async {
    final m = _Month()..over(6);
    m.money.useCatalogue.extensions
        .add((memberId: _member, period: '2027-03', halfDays: 10, lineId: null, paid: false));
    expect(await m.both('2027-03'), (24800, 24800));
  });

  test('a deal confirmed for next month leaves this month its running deal', () async {
    final m = _Month()..running();
    await m.confirm(17500, from: DateTime(2027, 4));
    expect(await m.both('2027-03'), (16000, 16000));
    expect(await m.both('2027-04'), (17500, 17500));
    final terms = await m.money.commercialTerms.fetchPriceNegotiation(_member);
    expect((terms.active?.feeCents, terms.next?.feeCents), (16000, 17500));
  });

  test('a new deal from this month leaves last month the deal it had', () async {
    final m = _Month()..running();
    await m.confirm(17500);
    expect(await m.both('2027-02'), (16000, 16000));
    expect(await m.both('2027-03'), (17500, 17500));
  });
}
