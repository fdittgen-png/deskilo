// SPDX-License-Identifier: AGPL-3.0-or-later
import 'payment_claims.dart';
import 'payment_method.dart';

/// #2591 — what is recorded against a member's account: a payment, a
/// consumed service, a bought package, and the requests to correct or
/// delete a usage record. Each creates what the server decides (often a
/// PENDING event); none of them reads.
abstract interface class MemberAccountCommands {
  /// Returns the pending event id. [method] is how the money moved
  /// (#154); null = not specified (renders method-less, like pre-#154
  /// events).
  ///
  /// [paidOn] is the day the money actually moved (0070) — recording on
  /// the 26th a transfer made on the 3rd must not date it the 26th; null
  /// = today. [period] is the month the payment SETTLES, which decides
  /// which bill and which invoice it lands on; null = the current month.
  Future<String> recordPayment({
    required String workspaceId,
    required String memberId,
    required int amountCents,
    String note,
    PaymentMethod? method,
    DateTime? paidOn,
    String? period,
  });

  /// #3556 (0797) — declares paid exactly the invoices of [claim]: a
  /// pending payment event naming them, applied to them once the business
  /// approves it. The event's id. Throws [ClaimRefused].
  Future<String> declareInvoicesPaid({
    required String workspaceId,
    required String memberId,
    required InvoiceClaim claim,
  });

  /// #3556 (0797) — withdraws the claim of my online payment [paymentId]:
  /// its invoices are free for another payment; money that still arrives
  /// is my credit, applied to no invoice. Throws [ClaimRefused].
  Future<void> withdrawPaymentClaim({
    required String workspaceId,
    required String paymentId,
  });

  /// #4140 (0800) — takes back my declared payment [eventId] while the
  /// business has not decided it: its invoices are free again and nobody is
  /// asked to confirm it. Throws [ClaimRefused] (DKC13 once decided).
  Future<void> withdrawPaymentDeclaration({
    required String workspaceId,
    required String eventId,
  });

  /// Records consumed services onto the monthly bill (#129, ADR 0008).
  /// Creates a PENDING service_charge event with a name+price snapshot —
  /// the ledger charge posts only on confirmation. Members self-report
  /// (subject = self); admins/owner may record for any member. Answers the
  /// event id.
  ///
  /// #5143 — filed once per [ServiceChargeRequest.requestId], at the unit
  /// price shown; another price that applies is refused (DK409, with the
  /// price that applies) and nothing is filed.
  Future<String> recordServiceCharge(ServiceChargeRequest charge);

  /// Buys a package (RPC `buy_package`): raises the caller's cap for the
  /// current period and posts the price as a charge on their bill. Only a
  /// member whose over-consumption policy is 'package' may buy. Returns the
  /// quota-extension id.
  Future<String> buyPackage(String workspaceId, String packageId);

  /// #833 — "I left before the booking ended; bill the time I was
  /// actually here." Only the member concerned may ask, and never
  /// decides it themselves. Returns the event id.
  Future<String> requestUsageCorrection(String recordId, {String reason});

  /// #833 — an admin removing a record; the member concerned validates
  /// it when a rule says so. Returns the event id, the first one again for
  /// the same [requestId].
  Future<String> requestUsageRecordDelete(String recordId, {String reason, required String requestId});
}

/// #5143 — one service charge as the person entered it. [period] is
/// 'yyyy-MM', a month 01 to 12. The same [requestId] again answers the first
/// event; [expectedUnitCents] is the unit price the person was shown.
class ServiceChargeRequest {
  const ServiceChargeRequest({
    required this.workspaceId,
    required this.subjectMemberId,
    required this.serviceId,
    required this.quantity,
    required this.period,
    required this.requestId,
    required this.expectedUnitCents,
  });

  final String workspaceId;
  final String subjectMemberId;
  final String serviceId;
  final int quantity;
  final String period;
  final String requestId;
  final int expectedUnitCents;
}
