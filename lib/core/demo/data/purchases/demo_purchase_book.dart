// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the state of the Demo's purchases: the documents the space holds, the claims and payables it owes, the
// answers kept per request id (a lost reply retried answers the same), and what the tests and the space wire. The
// units read and write it; the repository extends it, so the tests' fields stay where they were.
import '../fixture_clock.dart';
import 'demo_purchases_domain.dart';

/// An expense category as the Demo's purchases check it, read by `demoResolveCategory`: its id, its code (what a
/// member receipt's text names), the text a purchase filed under it keeps (its label, or its code for a built-in one
/// never renamed) and whether it is retired.
typedef DemoCategory = ({String id, String code, String filed, bool retired});

/// What a supplier owes for the part of the credit note [noteId] its bill could not take, since [day].
typedef DemoOwedCredit = ({String id, String noteId, int amountCents, DateTime day});

/// What the bank movement [lineId] paid back of the supplier's credit [creditId].
typedef DemoSupplierRefund = ({String creditId, String lineId, int amountCents});

/// What takes the bill [billId] in [b] back: the credit notes applied to it, and the withdrawal of a bill that gave way to
/// the supplier's invoice.
Iterable<PurchaseDetail> demoNotesOf(DemoPurchaseBook b, String billId) => b.held.where(
  (d) =>
      d.originalDocumentId == billId &&
      d.summary.kind == PurchaseKind.creditNote &&
      d.summary.state == PurchaseState.approved,
);

/// The state of the Demo's purchases, shared by the units that read and write it; `FakePurchaseRepository` extends
/// it, and the Demo's overrides wire into it what the space's other stores know.
abstract class DemoPurchaseBook {
  DemoPurchaseBook({String Function()? actor, this.workspaceId})
    : actor = actor ?? _defaultActor;

  static String _defaultActor() => 'member-1';

  /// The Demo's now; the space's money hands over its own.
  DateTime Function() clock = () => kTestNow;

  /// The country of the business, whose rule says when the tax of a supplier without a country is due.
  String country = '';

  /// The country of a supplier by its id; null (a test that wires none) reads as the business's own.
  String? Function(String supplierId)? supplierCountry;

  /// The name of a supplier by its id, which a bill saved here shows; null (a test that wires none) names nobody.
  String? Function(String supplierId)? supplierName;

  /// The day each document was approved here, by purchase: a bill without a date counts then.
  final Map<String, DateTime> approvedOn = {};

  /// Who acts in the Demo.
  final String Function() actor;

  /// The space's own currency; the repository holds it, so a mixin's default never shadows it.
  String get functionalCurrency;

  /// #3797 — the one space these documents are read for (null: any, a test).
  final String? workspaceId;

  /// Whether the documents answer for [asked].
  bool holds(String asked) => workspaceId == null || workspaceId == asked;

  /// The expense categories [workspaceId] holds, active and retired, as the Demo keeps them: a bill or a member
  /// receipt is filed only under one it offers. Wired by the Demo's purchase overrides; null (a test that wires none)
  /// checks no category.
  /// Plain records rather than the money feature's category type, so the Demo's units take no more of that feature.
  Future<List<DemoCategory>> Function(String workspaceId)? expenseCategories;

  /// The categories [workspaceId] holds, read before a write so the write itself stays synchronous and a replayed
  /// request is answered before any category is checked; null when none are wired.
  Future<List<DemoCategory>?> offeredCategories(String workspaceId) async => expenseCategories?.call(workspaceId);

  /// Whether the one acting in [workspaceId] holds the bills right (`managePurchases`), which the server asks before a
  /// supplier bill or credit note is edited; null (a test that wires none) lets everyone, so no save is refused for it.
  bool Function(String workspaceId)? mayCaptureBills;

  /// Told when an offset settles an invoice: the demo's then stands paid.
  void Function(String invoiceId, int cents)? onOffset;

  /// Told when a credit note ended the hold on its bill, with what the server's event says: the bill, the note and its
  /// amount.
  void Function(String actorId, Map<String, Object?> payload)? onHoldEnded;

  /// What the applied credit note of a price did to the goods of its order; null (a space without a stock) says nothing.
  Future<CreditedGoods?> Function(String noteId)? creditedGoodsOf;

  /// Whether the books of a day are closed; null (a space without books) closes none.
  bool Function(DateTime day)? booksClosedOn;

  /// The VAT rate of each claim's receipt (the demo states what the server would have read from the lines).
  final Map<String, double> claimRates = {};

  final List<PurchaseDetail> held = [];
  List<PurchaseDetail> get documents => List.unmodifiable(held);

  /// The claims the demo shows; the server derives them from approved receipts, the demo only keeps what a test or a
  /// scenario hands it.
  final List<PayableRow> payables = [];

  /// What the suppliers owe, in the order the notes were applied. What was used of it stands in the allocations.
  final List<DemoOwedCredit> owedCredits = [];

  /// What the suppliers paid back of their credits, by the bank movement that brought it; a refund taken back is gone.
  final List<DemoSupplierRefund> refunds = [];

  /// The purchase each document request answered.
  final Map<String, String> requests = {};

  /// #5201 -- the bank debit each bill was recorded from, by purchase.
  final Map<String, String> sourceLines = {};

  /// The member who saved each member receipt first, by purchase: the one member whose save may change it, as the
  /// server's submitter column keeps it. A receipt a test or a scenario hands over directly has none and is not checked.
  final Map<String, String> receiptSubmitter = {};

  /// The obligation each settlement request answered.
  final Map<String, PurchaseObligation> settled = {};

  /// The index of the document [id], or -1.
  int doc(String id) => held.indexWhere((d) => d.summary.id == id);

  /// The index of the payable of [obligationId], or -1.
  int row(String obligationId) =>
      payables.indexWhere((r) => r.obligation.id == obligationId);

  /// The index of what the bill [billId] owes its supplier, or -1.
  int supplierRow(String billId) => payables.indexWhere(
    (r) => r.obligation.purchaseId == billId && r.obligation.creditorKind == CreditorKind.supplier,
  );

  /// Puts [o] in place of payable [i]'s obligation.
  void store(int i, PurchaseObligation o) =>
      payables[i] = PayableRow(obligation: o, purchase: payables[i].purchase);
}
