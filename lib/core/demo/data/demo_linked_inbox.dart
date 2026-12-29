// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What linked businesses sent to one Demo business, in memory: read and taken over by the server's rules
// (einvoice_inbox_entry_v1, take_over_einvoice_v1), with its answers and its codes.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show Invoice;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import '../../codes/pg_code.dart';
import '../seed/purchasing/demo_purchasing_domain.dart';

/// What the visitor may do with what linked businesses sent: see the finances, record purchases; and whether the business has
/// its purchases switched on.
typedef DemoInboxGates = ({bool sees, bool records, bool purchasesOn});

/// The delivered invoices of one business, among the other [documents] of its inbox.
mixin DemoLinkedInbox implements LinkedInvoiceInbox {
  /// Every document of the inbox, the newest first.
  List<InboxDocument> get documents;

  /// The purchase a document is the evidence of, as the purchases of the Demo say it; null: none is linked.
  String? Function(String documentId) evidenceOf = (_) => null;

  /// What linked businesses sent, by the id of the entry; each stands among [documents] too.
  final Map<String, LinkedInvoiceEntry> delivered = {};

  /// Of a credit note, the entry of the invoice it corrects, by its own entry.
  final Map<String, String> _creditedEntry = {};

  /// Saves the purchase of an entry and links the two, as the purchases of the Demo do it; null where there are none.
  Future<String> Function(String workspaceId, String documentId, PurchaseDraft draft, String requestId)?
  recordPurchase;

  /// The purchase with this id as an entry names it; null where the business has none.
  LinkedRecord? Function(String purchaseId) purchaseOf = (_) => null;

  /// The one bill of a supplier with this number that was neither rejected nor cancelled.
  LinkedRecord? Function(String supplierId, String number) billNumbered = (_, _) => null;

  /// The one order to a supplier whose number stands in the reference its invoice gives.
  LinkedRecord? Function(String supplierId, String reference) orderNamed = (_, _) => null;

  /// The visitor's rights in this business; everything where nobody asks.
  Future<DemoInboxGates> Function() gates = () async => (sees: true, records: true, purchasesOn: true);

  /// Told when somebody of this business opens an entry.
  void Function(String documentId) onOpened = (_) {};

  /// Refuses a document of the inbox for [reason].
  Future<void> reject(String documentId, String reason);

  /// The earlier document [document] shares supplier, number, date and totals with, and what differs between the two; null
  /// where there is none, or nothing differs. A due date is compared where both have one, the lines and the accounts where
  /// both are known; [entry] knows them of [document], a file alone does not.
  SameNumberAs? sameNumberAs(InboxDocument document, {LinkedInvoiceEntry? entry}) {
    for (final other in documents.reversed) {
      if (other.supplierId != document.supplierId ||
          _spaceless(other.number) != _spaceless(document.number) ||
          other.issueDate != document.issueDate ||
          other.isCreditNote != document.isCreditNote ||
          other.currency != document.currency ||
          (other.netCents, other.grossCents) != (document.netCents, document.grossCents)) {
        continue;
      }
      final known = delivered[other.id];
      final (due, dueBefore) = (document.dueDate, other.dueDate);
      final differs = {
        if (due != null && dueBefore != null && due != dueBefore) 'due_date',
        if (entry != null && known != null) ...[
          if (!_sameLines(entry.lines, known.lines)) 'lines',
          if (entry.accounts.isNotEmpty && known.accounts.isNotEmpty && !_sameAccounts(entry, known)) 'pay_to',
        ],
      };
      if (differs.isNotEmpty) return (issueDate: other.issueDate, dueDate: other.dueDate, differs: differs);
    }
    return null;
  }

  /// A number as the server compares it: without spaces and case.
  static String _spaceless(String number) => number.replaceAll(RegExp(r'\s'), '').toUpperCase();

  /// Whether two invoices charge the same, line by line.
  static bool _sameLines(List<LinkedInvoiceLine> a, List<LinkedInvoiceLine> b) =>
      a.length == b.length &&
      a.indexed.every((l) {
        final (mine, other) = (l.$2, b[l.$1]);
        return (mine.text, mine.quantity, mine.unit, mine.netCents, mine.vatPercent) ==
            (other.text, other.quantity, other.unit, other.netCents, other.vatPercent);
      });

  /// Whether two invoices are paid on the same accounts, in whichever order they name them.
  static bool _sameAccounts(LinkedInvoiceEntry a, LinkedInvoiceEntry b) =>
      a.accounts.length == b.accounts.length && a.accounts.every(b.accounts.contains);

  /// Puts the invoice [entry] of a linked business into the inbox; [creditedEntry] is the entry of the invoice a credit note
  /// corrects.
  void deliver(LinkedInvoiceEntry entry, {String? creditedEntry}) {
    delivered[entry.document.id] = entry;
    if (creditedEntry != null) _creditedEntry[entry.document.id] = creditedEntry;
    documents.insert(0, entry.document);
  }

  /// [document] with the purchase it is in. A delivered one is matched once that purchase is approved.
  InboxDocument standing(InboxDocument document) {
    final purchase = evidenceOf(document.id);
    if (purchase == null) return document;
    final approved = delivered.containsKey(document.id) && purchaseOf(purchase)?.state == PurchaseState.approved.name;
    return document.copyWith(
      purchaseId: purchase,
      status: approved && document.status == InboxStatus.received ? InboxStatus.matched : null,
    );
  }

  /// The document [id] as it stands now.
  InboxDocument _now(String id) => standing(documents.firstWhere((d) => d.id == id));

  @override
  Future<LinkedInvoiceEntry> fetchEntry(String documentId) async {
    if (!(await gates()).sees) throw _unknown;
    final entry = _entry(documentId);
    onOpened(documentId);
    return entry;
  }

  static const _unknown = PostgrestException(message: 'unknown document', code: DkCode.dkn01);

  /// The entry [id] with everything the business knows of it by now.
  LinkedInvoiceEntry _entry(String id) {
    final sent = delivered[id] ?? (throw _unknown);
    final document = _now(id);
    final purchase = document.purchaseId;
    final supplier = document.supplierId;
    return LinkedInvoiceEntry(
      document: document,
      lines: sent.lines,
      supplierName: sent.supplierName,
      orderReference: sent.orderReference,
      order: sent.order ?? (supplier == null ? null : orderNamed(supplier, sent.orderReference)),
      creditedNumber: sent.creditedNumber,
      creditedPurchase: sent.creditedPurchase ?? _creditedBill(id, supplier, sent.creditedNumber),
      purchase: purchase == null ? sent.purchase : purchaseOf(purchase) ?? (id: purchase, number: '', state: ''),
      // an entry that says how its account stands is believed
      account: sent.account == LinkedAccount.unknown ? _accountOf(sent) : sent.account,
      accounts: sent.accounts,
    );
  }

  /// The bill recorded for the invoice the credit note [id] corrects: the one its entry became, else the one with its number.
  LinkedRecord? _creditedBill(String id, String? supplierId, String number) {
    if (number.isEmpty) return null;
    final entry = _creditedEntry[id];
    final became = entry == null ? null : evidenceOf(entry);
    final bill = became == null ? null : purchaseOf(became);
    if (bill != null && !_ended(bill)) return bill;
    return supplierId == null ? null : billNumbered(supplierId, number);
  }

  /// Whether [purchase] was rejected or cancelled.
  static bool _ended(LinkedRecord? purchase) =>
      purchase?.state == PurchaseState.rejected.name || purchase?.state == PurchaseState.cancelled.name;

  /// How the accounts of [entry] stand to those of the last invoices of its seller that were decided.
  LinkedAccount _accountOf(LinkedInvoiceEntry entry) {
    if (entry.accounts.isEmpty) return LinkedAccount.none;
    final document = entry.document;
    final before = [
      for (final other in delivered.values)
        if (other.document.id != document.id &&
            other.document.supplierId == document.supplierId &&
            !other.document.isCreditNote &&
            other.accounts.isNotEmpty &&
            _now(other.document.id).status == InboxStatus.matched)
          other,
    ];
    if (before.isEmpty) return LinkedAccount.first;
    final last = before.map((e) => e.document.issueDate).reduce((a, b) => a.compareTo(b) > 0 ? a : b);
    final known = before.where((e) => e.document.issueDate == last);
    final same =
        !document.checkReasons.contains(InboxCheck.payTo) &&
        known.every((e) => entry.accounts.every(e.accounts.contains));
    return same ? LinkedAccount.same : LinkedAccount.changed;
  }

  @override
  Future<TakenOver> takeOver(String workspaceId, String documentId, PurchaseDraft draft, String requestId) async {
    final may = await gates();
    if (!may.records) {
      throw const PostgrestException(message: 'taking over an invoice is not available', code: DkCode.dkn01);
    }
    final record = recordPurchase;
    if (!may.purchasesOn || record == null) {
      throw const PostgrestException(
        message: 'purchases are switched off in this space',
        code: PgCode.featureNotSupported,
      );
    }
    final entry = _entry(documentId);
    final there = entry.purchase;
    if (entry.document.status == InboxStatus.rejected ||
        _ended(there) ||
        entry.document.status == InboxStatus.matched && there == null) {
      throw const PostgrestException(message: 'this invoice was already decided', code: DkCode.dkd01);
    }
    if (there != null) return (purchaseId: there.id, created: false);
    final supplier = draft.toPayload()['supplier_id'];
    if (supplier != null && supplier != entry.document.supplierId) {
      throw const PostgrestException(message: 'the invoice belongs to another supplier', code: DkCode.dkg11);
    }
    return (purchaseId: await record(workspaceId, documentId, draft, requestId), created: true);
  }
}

/// The accounts [invoice] asks to be paid on, as the server compares them: an IBAN alone, another number with its bank. An
/// invoice that froze none is paid on the seller's [current] ones.
List<PayToAccount> demoPayToOf(Invoice invoice, Map<String, Object?> current) {
  final payTo = switch (invoice.legalSnapshot?['payment']) {
    final Map<String, Object?> frozen => frozen,
    _ => current,
  };
  String said(String key) => '${payTo[key] ?? ''}'.replaceAll(RegExp(r'\s'), '').toUpperCase();
  final bank = said('bank_code').isEmpty ? said('bic') : said('bank_code');
  final iban = RegExp(r'^[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}$');
  return {
    for (final key in const ['iban', 'qr_iban', 'account_number'])
      if (said(key) case final number when number.isNotEmpty)
        (account: number, bankCode: iban.hasMatch(number) ? '' : bank),
  }.toList();
}
