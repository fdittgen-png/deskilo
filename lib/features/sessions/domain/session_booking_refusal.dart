// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 -- why the server refused a booking (DKO08, 1078): the reason its detail names, decoded once.
library;

/// The reason of a refused booking; [notBookable] answers a reason this app does not know.
enum SessionBookingRefusal {
  notOpen('not_open'),
  closed('closed'),
  full('full'),
  waitingClosed('waiting_closed'),
  tooMany('too_many'),
  clash('clash'),
  paymentNeeded('payment_needed'),
  notAllowed('not_allowed'),
  offerExpired('offer_expired'),
  // #3637 (1176) -- the appointment's time is not free (any more): the detail names the next free times
  taken('taken'),
  notBookable('not_bookable');

  const SessionBookingRefusal(this.wire);

  /// The reason as the server writes it.
  final String wire;

  /// The refusal [reason] names; [notBookable] for anything else.
  static SessionBookingRefusal of(String? reason) =>
      values.where((r) => r.wire == reason).firstOrNull ?? notBookable;
}
