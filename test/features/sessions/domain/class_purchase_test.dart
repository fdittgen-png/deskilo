// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The purchase of a place in a class, read where the server's answer is read: the offer's passes, pending purchase and
// late money; a purchase answer that held a place against one that booked directly; a state this app does not know
// read as unknown; and the time left of a hold, rounded up so a hold with seconds left never reads as ended.
import 'package:deskilo/features/money/domain/late_deposits.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/sessions/domain/class_purchase.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_booking_refusal.dart';
import 'package:flutter_test/flutter_test.dart';

const _held = {
  'purchase_id': 'pp1',
  'state': 'held',
  'booking_id': 'b1',
  'session_id': 's1',
  'hold_until': '2026-12-10T09:25:00Z',
  'invoice_id': 'inv1',
  'number': 'F-0042',
  'total_minor': 6000,
  'currency': 'EUR',
  'product': 'Cinq cours',
  'late_minor': 0,
  'reconcile_state': null,
};

void main() {
  test('the offer reads its seller, rules, passes, pending purchase and late money', () {
    final offer = classBuyOfferFromJson({
      'seller': 'Studio Place',
      'cancel_hours': 12,
      'hold_minutes': 30,
      'covered': false,
      'products': [
        {'id': 'p5', 'name': 'Cinq cours', 'price_minor': 6000, 'currency': 'EUR'},
      ],
      'pending': _held,
      'late': [
        {..._held, 'purchase_id': 'old', 'state': 'lapsed', 'late_minor': 6000, 'reconcile_state': 'kept_as_credit'},
      ],
    });

    expect((offer.seller, offer.cancelHours, offer.holdMinutes, offer.covered), ('Studio Place', 12, 30, false));
    expect(offer.products.single.priceMinor, 6000);
    expect(offer.pending?.number, 'F-0042');
    expect(offer.late.single.state, ClassPurchaseState.lapsed);
    expect(offer.late.single.lateState, LateDepositState.keptAsCredit);
  });

  test('a guest offer carries the buyer to confirm; an offer of the release before is a member\'s', () {
    final guest = classBuyOfferFromJson({
      'seller': 'Studio Place',
      'guest': true,
      'buyer': {'first_name': 'Gaston', 'last_name': 'Roux', 'city': 'Lyon', 'country_code': 'FR'},
    });
    expect((guest.guest, guest.buyer.fullName, guest.buyer.city), (true, 'Gaston ROUX', 'Lyon'));
    final member = classBuyOfferFromJson({'seller': 'Studio Place', 'buyer': null});
    expect((member.guest, member.buyer), (false, PersonalInfo.empty));
  });

  test('what an invoice still needs from its buyer: a name or a company, a street, a city, a country', () {
    expect(classBuyerMissing(PersonalInfo.empty), ClassBuyerField.values);
    expect(classBuyerMissing(const PersonalInfo(company: 'Hugo SARL', street: '5 rue W', city: ' ', countryCode: 'FR')),
        [ClassBuyerField.city]);
    expect(classBuyerMissing(const PersonalInfo(lastName: 'Roux', street: '2 rue Y', city: 'Lyon', countryCode: 'fr')), isEmpty);
  });

  test('a purchase answer holds a place; a direct booking names only its state', () {
    final held = classBuyOutcomeFromJson({..._held, 'replayed': false});
    expect(held.booking, SessionBookingState.held);
    expect(held.purchase?.id, 'pp1');

    final booked = classBuyOutcomeFromJson({'state': 'booked', 'booking_id': 'b2', 'session_id': 's1'});
    expect(booked.booking, SessionBookingState.booked);
    expect(booked.purchase, isNull);
  });

  test('a state this app does not know is unknown and an absent offer field is empty', () {
    expect(classPurchaseFromJson({..._held, 'state': 'refunded_twice'}).state, ClassPurchaseState.unknown);
    final bare = classBuyOfferFromJson({'seller': 'Studio Place'});
    expect(bare.products, isEmpty);
    expect(bare.pending, isNull);
    expect(bare.late, isEmpty);
  });

  test('the time left rounds up to whole minutes and is 0 once the hold has ended', () {
    final purchase = classPurchaseFromJson(_held);
    expect(purchase.minutesLeft(DateTime.utc(2026, 12, 10, 9)), 25);
    expect(purchase.minutesLeft(DateTime.utc(2026, 12, 10, 9, 24, 30)), 1);
    expect(purchase.minutesLeft(DateTime.utc(2026, 12, 10, 9, 25)), 0);
    expect(purchase.minutesLeft(DateTime.utc(2026, 12, 10, 10)), 0);
  });
}
