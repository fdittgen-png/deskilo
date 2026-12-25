// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An invoice a linked business issued to this one, as the inbox holds it: who sent it, what it says line by line, the order
// and the bill it names, and the lines of the bill or credit note it becomes. Every amount is the seller's.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'einvoice_inbox.dart';
import 'purchase.dart';

/// One line of a delivered invoice, in the seller's words and amounts.
class LinkedInvoiceLine {
  const LinkedInvoiceLine({
    required this.text,
    required this.netCents,
    required this.taxCents,
    required this.vatPercent,
    this.quantity = 1,
    this.unit = '',
    this.isService = true,
  });

  /// Reads one element of the entry's `lines`.
  factory LinkedInvoiceLine.of(Object? raw) {
    final r = JsonReader.of(raw, context: 'einvoice_inbox_entry_v1.lines');
    return LinkedInvoiceLine(
      text: r.stringOr('text'),
      netCents: r.intOrNull('net_cents') ?? 0,
      taxCents: r.intOrNull('tax_cents') ?? 0,
      vatPercent: r.doubleOrNull('vat_percent') ?? 0,
      quantity: r.doubleOrNull('quantity') ?? 1,
      unit: r.stringOr('unit'),
      isService: r.stringOr('supply', 'service') != 'goods',
    );
  }

  final String text;
  final int netCents;
  final int taxCents;
  final double vatPercent;
  final double quantity;
  final String unit;
  final bool isService;

  /// The line with its VAT.
  int get grossCents => netCents + taxCents;

  /// The line as a purchase holds it, before anything is said of its purpose and its deductible share.
  PurchaseLineDraft get asDraft => PurchaseLineDraft(
    grossCents: grossCents,
    description: text,
    taxCents: taxCents,
    taxRatePercent: vatPercent,
    quantity: quantity > 0 ? quantity : 1,
    unit: unit,
    isService: isService,
  );
}

/// How the account of an invoice stands to the one the last decided invoice of its seller named.
enum LinkedAccount {
  /// The invoice names no account.
  none,

  /// No invoice of this seller was decided before.
  first,
  same,
  changed,

  /// The server does not say, or says a word this version of the app does not know.
  unknown;

  /// Reads the server's word.
  static LinkedAccount of(String? word) => values.firstWhere((v) => v.name == word, orElse: () => unknown);
}

/// One account the seller wants to be paid on, with the code of its bank where the invoice has one.
typedef PayToAccount = ({String account, String bankCode});

/// A record the entry names: its id, the number people know it by, and its state.
typedef LinkedRecord = ({String id, String number, String state});

/// What `einvoice_inbox_entry_v1` answers of one invoice of the inbox.
class LinkedInvoiceEntry {
  const LinkedInvoiceEntry({
    required this.document,
    this.lines = const [],
    this.supplierName = '',
    this.orderReference = '',
    this.order,
    this.creditedNumber = '',
    this.creditedPurchase,
    this.purchase,
    this.account = LinkedAccount.unknown,
    this.accounts = const [],
  });

  /// Reads the server's answer.
  factory LinkedInvoiceEntry.of(Object? raw) {
    final r = JsonReader.of(raw, context: 'einvoice_inbox_entry_v1');
    LinkedRecord? record(String key, String number) => switch (r.objectOrNull(key)) {
      final o? => (id: o.string('id'), number: o.stringOr(number), state: o.stringOr('state')),
      null => null,
    };
    final supplier = r.objectOrNull('supplier');
    return LinkedInvoiceEntry(
      document: InboxDocument.fromRow({...r.json, 'supplier_id': supplier?.stringOrNull('id')}),
      lines: [for (final l in r.list('lines')) LinkedInvoiceLine.of(l)],
      supplierName: supplier?.stringOr('name') ?? '',
      orderReference: r.stringOr('order_reference'),
      order: record('order', 'number'),
      creditedNumber: r.stringOr('credited_number'),
      creditedPurchase: record('credited_purchase', 'reference'),
      purchase: record('purchase', 'reference'),
      account: LinkedAccount.of(r.stringOrNull('account')),
      accounts: [
        for (final a in r.list('accounts'))
          if (JsonReader.of(a, context: 'einvoice_inbox_entry_v1.accounts') case final said)
            (account: said.stringOr('account'), bankCode: said.stringOr('bank_code')),
      ],
    );
  }

  /// Its number, days, currency, totals and state, as the list of the inbox has them.
  final InboxDocument document;
  final List<LinkedInvoiceLine> lines;

  /// The linked supplier's name in this business; empty where the entry has none.
  final String supplierName;

  /// The order number the seller wrote, and the one order of this business it names.
  final String orderReference;
  final LinkedRecord? order;

  /// For a credit note: the number of the invoice it corrects, and the bill recorded for that one.
  final String creditedNumber;
  final LinkedRecord? creditedPurchase;

  /// The purchase the entry was taken over into; null while there is none.
  final LinkedRecord? purchase;

  /// Whether the accounts it names are known from this seller, and which they are.
  final LinkedAccount account;
  final List<PayToAccount> accounts;

  /// The document types the server records as a credit note; every other one, a corrected invoice too, becomes a bill that is paid.
  static const _creditNoteTypes = {'381', '396', '261'};

  /// The accounts a person asks the seller about before paying; none on a credit note, which nobody pays.
  List<PayToAccount> get accountsToAsk => switch (account) {
    LinkedAccount.first || LinkedAccount.changed when !_creditNoteTypes.contains(document.documentType) => accounts,
    _ => const [],
  };

  /// The seller as this business knows it, else as the invoice names it.
  String get seller => supplierName.isEmpty ? document.supplierName : supplierName;

  /// Whether the lines come to the totals of the invoice, so that they may stand for it.
  bool get linesAddUp =>
      lines.isNotEmpty &&
      lines.every((l) => l.grossCents > 0) &&
      lines.fold(0, (sum, l) => sum + l.grossCents) == document.grossCents &&
      (document.taxCents == null || lines.fold(0, (sum, l) => sum + l.taxCents) == document.taxCents);

  /// The lines of the purchase. An invoice without lines, or with lines that do not come to its total, becomes one line with the
  /// totals, as a received file does: the total is never another than the seller's.
  List<PurchaseLineDraft> get purchaseLines =>
      linesAddUp ? [for (final l in lines) l.asDraft] : [PurchaseLineDraft(grossCents: document.grossCents, taxCents: document.taxCents)];
}

/// What `take_over_einvoice_v1` answers: the purchase, and whether this call made it. False: it was there already.
typedef TakenOver = ({String purchaseId, bool created});

/// Whether the delivered [document] still waits for a person. One in a draft or in a purchase that waits for its decision does
/// not; [purchaseState] is the state of the purchase it is in, null while that is not known.
bool linkedInvoiceWaits(InboxDocument document, {PurchaseState? purchaseState}) =>
    document.isDelivered &&
    document.status == InboxStatus.received &&
    (document.purchaseId == null || (purchaseState != null && purchaseState != PurchaseState.draft && purchaseState != PurchaseState.pending));

/// The part of the inbox that holds what linked businesses sent.
abstract interface class LinkedInvoiceInbox {
  /// The entry [documentId] with everything it says.
  Future<LinkedInvoiceEntry> fetchEntry(String documentId);

  /// Saves [draft] as the purchase of the entry [documentId] and links the two, in one step under [requestId].
  Future<TakenOver> takeOver(String workspaceId, String documentId, PurchaseDraft draft, String requestId);
}
