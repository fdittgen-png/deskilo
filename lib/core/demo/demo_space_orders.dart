// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- the sales orders, one store per Demo space, built when first
// read and kept for the session. Atelier du Marché (the reference space) took a
// telephone order from Atelier Lumi on Monday, confirmed as ORD-2026-0001, and
// holds the draft of another for Hanna Weiss; every other space starts with
// none. The orders are synthetic and belong to the Demo alone.
import '../../features/money/domain/standalone_invoice.dart';
import '../time/calendar_days.dart';
import 'data/fake_customer_orders.dart';
import 'demo_fixture.dart';
import 'demo_spaces.dart';

final _made = Expando<Map<DemoSpaceKey, FakeCustomerOrderRepository>>('demo sales orders');

const _aprons = StandaloneLine(
  description: 'Linen apron',
  quantity: '12',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '24',
);

const _workshop = StandaloneLine(
  description: 'Workshop day',
  quantity: '1',
  unitCode: 'day',
  unitLabel: 'd',
  unEceCode: 'DAY',
  unitPrice: '650',
);

/// The sales orders of [key]'s space in [fixture]'s session.
FakeCustomerOrderRepository demoCustomerOrders(DemoFixture fixture, DemoSpaceKey key) =>
    (_made[fixture] ??= {}).putIfAbsent(key, () {
      final now = fixture.seededAt;
      final orders = FakeCustomerOrderRepository(clock: () => now);
      if (key != DemoSpaceKey.home) return orders;
      final today = DateTime(now.year, now.month, now.day);
      // Monday of this week: the day the telephone order came in.
      final monday = addCalendarDays(today, 1 - today.weekday);
      return orders
        ..seedConfirmed(
          key.id,
          subjectId: 'demo-customer-lumi',
          lines: const [_aprons],
          orderedOn: monday,
          extras: (
            requestedOn: addCalendarDays(monday, 3),
            buyerReference: 'By telephone',
            notes: 'Delivered to the shop, rue du Port.',
          ),
        )
        ..seedDraft(key.id, subjectId: 'demo-customer-weiss', lines: const [_workshop], orderedOn: today);
    });
