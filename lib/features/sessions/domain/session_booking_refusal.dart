// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 -- why the server refused a booking (DKO08, 1078): the reason its detail names, decoded once.
library;

/// What the invoice of a class pass needs from its buyer, as a refused purchase names what is missing.
enum ClassBuyerField { name, street, city, country }

/// The reason of a refused booking; [other] answers a reason this app does not know.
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
  // #3637 (1196) -- a move refused: no booking still to come; its free cancellation has ended; for a class also a date of
  // another class, or a place with an invoice of its own, which the desk moves
  notMovable('not_movable'),
  tooLate('too_late'),
  otherClass('other_class'),
  placeInvoiced('place_invoiced'),
  // #4356 -- a holder of bookOwnAppointments booking with another practitioner; #3635 and #4356 -- a new client
  // without a name
  ownOnly('own_only'),
  clientName('client_name'),
  // a class place bought: the person holds as many unpaid places as the business allows (the detail names how many),
  // already holds this class unpaid, let a held place go too recently (the detail names the wait), is no member of a
  // business that sells to its members only, or left out something the invoice needs (the detail names what)
  tooManyUnpaid('too_many_unpaid'),
  purchasePending('purchase_pending'),
  purchaseCooldown('purchase_cooldown'),
  guestPurchaseOff('guest_purchase_off'),
  buyerIncomplete('buyer_incomplete'),
  // a withdrawal notice refused: its last day is over, one class on a fixed date is left out, the purchase ended unpaid
  withdrawClosed('withdraw_closed'),
  withdrawDatedClass('withdraw_dated_class'),
  withdrawEnded('withdraw_ended'),
  // a compensation on arrhes refused: not arrhes, no paid deposit, more than the deposit, or no right to issue it
  compensation('compensation'),
  // the desk's reassignment of an appointment refused: the practitioner does not give the service, is not free then
  // (the detail names their next free time), or the room is not free then
  notDelivered('not_delivered'),
  practitionerBusy('practitioner_busy'),
  noRoom('no_room'),
  // a class joined on request (1257): booked directly while it takes requests, or a request sent to a class booked
  // directly; requests closed (the detail names the hours); the person already has a place; a request already waiting;
  // a message too long (the detail names the most); a decision on one's own request; a request already answered or
  // withdrawn; an acceptance refused because the class is full; a decline's reason too long (the detail names the most)
  requestNeeded('request_needed'),
  requestDirect('request_direct'),
  requestsClosed('requests_closed'),
  alreadyBooked('already_booked'),
  requestWaiting('request_waiting'),
  messageTooLong('message_too_long'),
  ownRequest('own_request'),
  requestDecided('request_decided'),
  requestFull('request_full'),
  reasonTooLong('reason_too_long'),
  notBookable('not_bookable'),
  // a course: one of its sessions booked alone (the detail names the course), its price changed since the person saw it
  // (the detail names the new one), or one of its dates being paid online at this moment
  courseOnly('course_only'),
  priceChanged('price_changed'),
  purchaseRunning('purchase_running'),
  other('');

  const SessionBookingRefusal(this.wire);

  /// The reason as the server writes it.
  final String wire;

  /// The refusal [reason] names; [other] for anything else.
  static SessionBookingRefusal of(String? reason) =>
      values.where((r) => r.wire == reason).firstOrNull ?? other;
}
