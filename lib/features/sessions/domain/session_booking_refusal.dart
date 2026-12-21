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
  // #3637 -- a deposit: not invoiced in this country (or the invoices it needs are off); its hold would outlast the free
  // cancellation; the person holds as many unpaid deposits as the business allows (the detail names how many)
  depositUnsupported('deposit_unsupported'),
  depositTooLate('deposit_too_late'),
  depositPending('deposit_pending'),
  // #3637 (1196) -- a move refused: not an appointment still to come; its free cancellation has ended
  notMovable('not_movable'),
  tooLate('too_late'),
  // #4356 -- a holder of bookOwnAppointments booking with another practitioner; #3635 and #4356 -- a new client
  // without a name
  ownOnly('own_only'),
  clientName('client_name'),
  // a class place bought: the person holds as many unpaid places as the business allows (the detail names how many),
  // already holds this class unpaid, let a held place go too recently (the detail names the wait), or is no member of
  // the business: an account that is no member buys no pass
  tooManyUnpaid('too_many_unpaid'),
  purchasePending('purchase_pending'),
  purchaseCooldown('purchase_cooldown'),
  guestPurchaseOff('guest_purchase_off'),
  // a compensation on arrhes refused: not arrhes, no paid deposit, more than the deposit, or no right to issue it
  compensation('compensation'),
  // the desk's reassignment of an appointment refused: the practitioner does not give the service, is not free then
  // (the detail names their next free time), or the room is not free then
  notDelivered('not_delivered'),
  practitionerBusy('practitioner_busy'),
  noRoom('no_room'),
  notBookable('not_bookable');

  const SessionBookingRefusal(this.wire);

  /// The reason as the server writes it.
  final String wire;

  /// The refusal [reason] names; [notBookable] for anything else.
  static SessionBookingRefusal of(String? reason) =>
      values.where((r) => r.wire == reason).firstOrNull ?? notBookable;
}
