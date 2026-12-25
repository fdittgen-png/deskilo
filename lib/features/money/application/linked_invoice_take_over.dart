// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Take over" on an invoice a linked business sent: the filled bill or credit note is saved and linked to the entry in one
// call, under one request for as long as its page is open.
import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/refusal_text.dart' show serverAnswered;
import '../domain/linked_invoice.dart';
import '../domain/purchase.dart';

/// Why the server does not take an invoice over.
enum TakeOverRefusal {
  /// The entry is not there, or the person may not manage the purchases.
  gone,
  purchasesOff,

  /// The request was used for something else.
  requestUsed,
  otherSupplier,

  /// It was rejected, or its purchase was.
  decided,

  /// A purchase of this supplier has this number already.
  recorded,
}

/// The refusal [error] carries; null for any other failure.
TakeOverRefusal? takeOverRefusalOf(Object error) => switch (serverErrorCode(error)) {
  DkCode.dkn01 => TakeOverRefusal.gone,
  PgCode.featureNotSupported => TakeOverRefusal.purchasesOff,
  DkCode.dk409 => TakeOverRefusal.requestUsed,
  DkCode.dkg11 => TakeOverRefusal.otherSupplier,
  DkCode.dkd01 => TakeOverRefusal.decided,
  DkCode.dkx09 => TakeOverRefusal.recorded,
  _ => null,
};

/// One person's intent to take over [entry]: opened once per page, so that a second press gives the same draft.
class LinkedInvoiceTakeOver {
  LinkedInvoiceTakeOver({required this.inbox, required this.workspaceId, required this.entry, required this.shown, this.orderId});

  /// Where it is taken over.
  final LinkedInvoiceInbox inbox;
  final String workspaceId;

  /// The invoice as the server holds it: what is saved is made of it.
  final LinkedInvoiceEntry entry;

  /// The same invoice as the page names it, which differs only while the app is filmed.
  final LinkedInvoiceEntry shown;

  /// The order of this business the invoice names, where orders are used.
  final String? orderId;

  /// The one request every press sends.
  final String requestId = newRequestId();

  /// The draft, once the server answered; null before.
  TakenOver? answer;
  bool _unanswered = false;

  /// The number to save where its field says [typed]: the seller's own while the page shows an invented one that nobody changed.
  String numberOf(String typed) => typed == shown.document.number.trim() ? entry.document.number : typed;

  /// Sends [draft]. A draft found there already is this person's own when an earlier press got no answer, somebody else's
  /// otherwise. What the server refuses is thrown.
  Future<TakenOver> send(PurchaseDraft draft) async {
    try {
      final said = await inbox.takeOver(workspaceId, entry.document.id, draft, requestId);
      return answer = (purchaseId: said.purchaseId, created: said.created || _unanswered);
    } on Object catch (e, st) {
      if (!serverAnswered(e)) _unanswered = true;
      Error.throwWithStackTrace(e, st);
    }
  }
}

/// The lines of the credit note [entry] on [bill]: the seller's words and amounts, with the purpose and the deductible share the
/// bill has for a line of the same VAT rate, else for its first one.
List<PurchaseLineDraft> creditedLinesOf(PurchaseDetail bill, LinkedInvoiceEntry entry) => [
  for (final l in entry.purchaseLines)
    () {
      final of = bill.lines.where((b) => b.taxRatePercent == l.taxRatePercent).firstOrNull ?? bill.lines.firstOrNull;
      final (tax, billed, deducted) = (l.taxCents, of?.taxCents ?? 0, of?.recoverableTaxCents);
      return PurchaseLineDraft(
        grossCents: l.grossCents,
        description: l.description,
        taxCents: tax,
        taxRatePercent: l.taxRatePercent,
        recoverableTaxCents: tax == null || deducted == null
            ? null
            : billed == 0
            ? 0
            : (tax * deducted / billed).round(),
        recognitionKind: of?.recognitionKind ?? 'unresolved',
        quantity: l.quantity,
        unit: l.unit,
        isService: l.isService,
      );
    }(),
];
