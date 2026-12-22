// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's order repository and the Demo's quotes tell each other: an
// order as its quote names it, and what an order takes from its accepted quote.
import 'demo_orders_domain.dart' show BillingPartyDraft;
import 'quotes/demo_quotes_domain.dart' show StandaloneLine;

/// #4623 SO2 -- the order of a quote as the quote names it: its id, its number and its state.
typedef DemoOrderOfQuote = ({String id, String? reference, String status});

/// #4623 SO2 -- what an order takes from its accepted quote.
typedef DemoQuoteForOrder = ({
  String subjectId,
  String? reference,
  // the accepted revision the lines are taken from: each order line names it as its origin
  int revision,
  List<StandaloneLine> lines,
  String customerReference,
  String notes,
  String? termsProfileId,
  // the day the accepted revision is wanted by, which the order takes unless it is past
  DateTime? wantedOn,
});

/// What the Demo's orders ask of the space's billing customers for a customer met once: the order makes it, edits it
/// while the order is a draft never confirmed, and lets it go with the draft; the customers' own rules apply.
abstract interface class DemoOneTimeCustomers {
  /// The one-time customer made for [requestId] (the same one when that request is asked again).
  Future<String> makeOneTime(String workspaceId, BillingPartyDraft draft, {required String requestId});

  /// Replaces the party of the one-time customer [subjectId] by [draft].
  Future<void> editOneTime(String workspaceId, String subjectId, BillingPartyDraft draft);

  /// Whether [subjectId] is a one-time customer of [workspaceId].
  bool isOneTime(String workspaceId, String subjectId);

  /// Removes the one-time customer [subjectId]; a regular customer stays.
  void releaseOneTime(String workspaceId, String subjectId);
}
