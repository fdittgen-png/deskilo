// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the state of the Demo's purchases: the documents the space holds, the claims and payables it owes, the
// answers kept per request id (a lost reply retried answers the same), and what the tests and the space wire. The
// units read and write it; the repository extends it, so the tests' fields stay where they were.
import 'demo_purchases_domain.dart';

abstract class DemoPurchaseBook {
  DemoPurchaseBook({String Function()? actor, this.workspaceId})
    : actor = actor ?? _defaultActor;

  static String _defaultActor() => 'member-1';

  /// Who acts in the Demo.
  final String Function() actor;

  /// The space's own currency; the repository holds it, so a mixin's default never shadows it.
  String get functionalCurrency;

  /// #3797 — the one space these documents are read for (null: any, a test).
  final String? workspaceId;

  /// Whether the documents answer for [asked].
  bool holds(String asked) => workspaceId == null || workspaceId == asked;

  /// Told when an offset settles an invoice: the demo's then stands paid.
  void Function(String invoiceId, int cents)? onOffset;

  /// The VAT rate of each claim's receipt (the demo states what the server would have read from the lines).
  final Map<String, double> claimRates = {};

  final List<PurchaseDetail> held = [];
  List<PurchaseDetail> get documents => List.unmodifiable(held);

  /// The claims the demo shows; the server derives them from approved receipts, the demo only keeps what a test or a
  /// scenario hands it.
  final List<PayableRow> payables = [];

  /// The purchase each document request answered.
  final Map<String, String> requests = {};

  /// #5201 -- the bank debit each bill was recorded from, by purchase.
  final Map<String, String> sourceLines = {};

  /// The obligation each settlement request answered.
  final Map<String, PurchaseObligation> settled = {};

  /// The index of the document [id], or -1.
  int doc(String id) => held.indexWhere((d) => d.summary.id == id);

  /// The index of the payable of [obligationId], or -1.
  int row(String obligationId) =>
      payables.indexWhere((r) => r.obligation.id == obligationId);

  /// Puts [o] in place of payable [i]'s obligation.
  void store(int i, PurchaseObligation o) =>
      payables[i] = PayableRow(obligation: o, purchase: payables[i].purchase);
}
