// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The server's words for what somebody decided on their own bill or claim as the only person who could. The page of the
// document and the activity log both read them.

/// What was decided by the only person who could; its name is the word the server records.
enum SoleDecisionKind {
  billApproved('bill_approved'),
  billRejected('bill_rejected'),
  holdReleased('hold_released'),
  creditApplied('credit_applied'),
  creditTakenBack('credit_taken_back'),
  billWithdrawn('bill_withdrawn'),
  claimOffset('claim_offset'),
  claimPaid('claim_paid'),
  paymentReversed('payment_reversed'),
  billPaid('bill_paid'),
  billTaxStated('bill_tax_stated'),
  requestAccepted('request_accepted'),
  requestDeclined('request_declined'),
  tillRefund('till_refund'),
  cashDifference('cash_difference');

  const SoleDecisionKind(this.wire);

  /// The server's word.
  final String wire;

  /// The name the wording chooses by for the server's [word]; a word this app does not know gets the general one.
  static String nameOf(String word) => values.where((v) => v.wire == word).firstOrNull?.name ?? 'other';
}
