// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the classes on the Demo's rosters of today cost and what paid their places, so the desk has something to settle:
// in the class under way Camille's pass paid and Jade owes the class; the no-show is covered by a membership. In Barre
// Emma owes the class and holds a pass that would pay it. In the closed class one place is owed and one is paid.
import '../../../features/sessions/data/in_memory_place_payments.dart';
import '../../../features/sessions/domain/roster_payment.dart';

const _currency = 'EUR';

/// The price of a place in each class, in cents.
const _prices = {
  'demo-roster-session-yoga': 1800,
  'demo-roster-session-pilates': 2200,
  'demo-roster-session-barre': 2000,
  'demo-roster-session-stretch': 1500,
};

/// What paid the places that are paid, by the name in their ids.
const _paid = {
  'camille': PlacePaidBy(PlacePaidKind.pass, left: 9),
  'hugo': PlacePaidBy(PlacePaidKind.membership),
  'louis': PlacePaidBy(PlacePaidKind.trial, left: 0),
  'max': PlacePaidBy(PlacePaidKind.pass, left: 4),
};

/// The places nobody paid yet, each with the class it is in.
const _open = {'jade': 'yoga', 'emma': 'barre', 'lea': 'stretch'};

/// The payment of the place of [person] on the Demo's rosters: paid, owed, or nothing for a place still held.
PlacePayment demoPlacePayment(String person) => PlacePayment(
  currency: _currency,
  paidBy: _paid[person],
  openMinor: switch (_open[person]) {
    final session? => _prices['demo-roster-session-$session'],
    null => null,
  },
);

/// The prices and the passes behind those places, for whoever walks in or is settled in the Demo.
InMemoryPlacePayments demoRosterPayments() => InMemoryPlacePayments(
  currency: _currency,
  prices: _prices,
  passes: {'demo-roster-member-camille': 9, 'demo-roster-member-emma': 5, 'demo-roster-member-max': 4},
);
