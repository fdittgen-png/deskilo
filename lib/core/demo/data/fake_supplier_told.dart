// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's suppliers are told of the invoices they send by a link, in memory. Both sides of a pair read it here: the
// buyer sets it at the link and refuses knowing it, the seller reads what became of an invoice, by the server's rules
// (set_supplier_told_of_refusals_v1, refuse_einvoice_v1, invoice_link_deliveries_v1).
import 'package:deskilo/features/money/domain/party_link.dart';
import 'package:deskilo/features/money/domain/supplier_told.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import '../../codes/pg_code.dart';
import '../seed/purchasing/demo_purchasing_domain.dart';
import 'demo_linked_inbox.dart';
import 'fake_business_links.dart' show LinkedBecame, LinkedInvoiceDelivery;

/// An invoice that reached a linked business: who sent it, who has it, and the buyer's link it came by.
typedef DemoSentInvoice = ({String seller, String buyer, String invoiceId, String linkId});

/// What suppliers are told, and what became of the invoices they sent.
class FakeSupplierTold implements SupplierToldRepository {
  /// Asks the rights of the signed-in person with [holds] and the links and inboxes of the Demo with the others.
  FakeSupplierTold({
    required this.holds,
    required this.recordsPurchases,
    required this.linkOf,
    required this.customerLinked,
    required this.inboxOf,
    required this.now,
  });

  /// Whether the signed-in person has a right in a business.
  final Future<bool> Function(String workspaceId, String right) holds;

  /// Whether a business has its purchases switched on.
  final bool Function(String workspaceId) recordsPurchases;

  /// The link of a business with a supplier, whoever asks; null when it has none with that id.
  final PartyLink? Function(String workspaceId, String linkId) linkOf;

  /// Whether a seller still holds a buyer as its linked customer.
  final bool Function(String seller, String buyer) customerLinked;

  /// The inbox of a business.
  final DemoLinkedInbox Function(String workspaceId) inboxOf;

  /// The business that is open, whose inbox is answered.
  String? Function() open = () => null;

  /// The moment a setting or a refusal is made.
  DateTime Function() now;

  /// Since when the supplier of each link is told; a link that tells nothing is not here.
  final Map<String, DateTime> _since = {};

  /// The invoices that arrived, by their entry in the inbox of the buyer.
  final Map<String, DemoSentInvoice> _sent = {};

  /// The entries somebody of the buyer opened.
  final Set<String> _opened = {};

  /// The refusals that were told, by the invoice.
  final Map<String, ({DateTime on, String reason})> _refused = {};

  /// A link whose supplier is told [since] before the visitor came.
  void seedTold(String linkId, DateTime since) => _since[linkId] = since;

  /// A refusal of [invoiceId] that was told [on] a day before the visitor came.
  void seedRefused(String invoiceId, DateTime on, String reason) => _refused[invoiceId] = (on: _dayOf(on), reason: reason);

  /// Notes that [invoice] is in the inbox of its buyer as [entryId].
  void arrived(String entryId, DemoSentInvoice invoice) => _sent[entryId] = invoice;

  /// Notes that somebody of the buyer opened [entryId].
  void opened(String entryId) => _opened.add(entryId);

  /// What the supplier of the own [link] of [workspaceId] is told, as the list of links says it.
  Future<SupplierTold> settingOf(String workspaceId, PartyLink link) async =>
      (on: _since.containsKey(link.id), maySet: await _answers(workspaceId));

  /// The [delivery] of [invoiceId] with what became of it: a refusal that was told, and "opened by nobody yet" only where
  /// it was delivered since the supplier is told.
  LinkedInvoiceDelivery readBySeller(String invoiceId, LinkedInvoiceDelivery delivery) {
    final refused = _refused[invoiceId];
    return LinkedInvoiceDelivery(
      delivery.at,
      businessId: delivery.businessId,
      business: delivery.business,
      became: refused != null
          ? LinkedBecame.refused
          : _isUnopened(invoiceId, delivery.at)
          ? LinkedBecame.unopened
          : LinkedBecame.handedOver,
      refusedOn: refused?.on,
      refusedReason: refused?.reason ?? '',
    );
  }

  @override
  Future<bool?> readsRefusal(String documentId) async {
    final inbox = await _inboxFor('viewFinances');
    final document = _documentIn(inbox, documentId);
    opened(documentId);
    return document.status == InboxStatus.received && _toldSince(documentId) != null;
  }

  @override
  Future<bool> refuse(String documentId, String reason, {required bool supplierReads}) async {
    final inbox = await _inboxFor('approveExpenses');
    final document = _documentIn(inbox, documentId);
    final told = _toldSince(documentId) != null;
    if (document.status == InboxStatus.received && told != supplierReads) return false;
    if (document.status != InboxStatus.received || _isHeld(inbox, document.purchaseId)) {
      throw const PostgrestException(message: 'this invoice was already decided', code: DkCode.dkd01);
    }
    final why = reason.trim();
    if (why.isEmpty || why.length > _longestReason) {
      throw const PostgrestException(message: 'a rejection needs a reason of 1-500 characters', code: PgCode.raiseException);
    }
    await inbox.reject(documentId, why);
    final sent = _sent[documentId];
    if (told && sent != null) _refused.putIfAbsent(sent.invoiceId, () => (on: _dayOf(now()), reason: why));
    return true;
  }

  @override
  Future<void> setTold(String workspaceId, String linkId, String requestId, {required bool on}) async {
    if (!await _answers(workspaceId)) {
      throw const PostgrestException(
        message: 'what a supplier is told is settled by whoever answers the inbox of bills',
        code: DkCode.dkn01,
      );
    }
    final link = linkOf(workspaceId, linkId);
    if (link == null) throw const PostgrestException(message: 'unknown link', code: DkCode.dkq01);
    if (!on) {
      _since.remove(linkId);
    } else if (link.state != BillingPartyLinkState.confirmed) {
      throw const PostgrestException(message: 'the link is not confirmed', code: DkCode.dkq22, details: 'no_link');
    } else {
      _since.putIfAbsent(linkId, now);
    }
  }

  /// The longest reason a refusal takes.
  static const _longestReason = 500;

  static const _unknown = PostgrestException(message: 'unknown inbox document', code: DkCode.dkn01);

  /// The calendar day of [moment].
  static DateTime _dayOf(DateTime moment) => DateTime(moment.year, moment.month, moment.day);

  /// Whether the signed-in person answers the inbox of bills of [workspaceId].
  Future<bool> _answers(String workspaceId) async =>
      recordsPurchases(workspaceId) &&
      await holds(workspaceId, 'approveExpenses') &&
      await holds(workspaceId, 'viewFinances');

  /// The inbox of the open business, for whoever has [right] there.
  Future<DemoLinkedInbox> _inboxFor(String right) async {
    final workspaceId = open();
    if (workspaceId == null || !await holds(workspaceId, right)) throw _unknown;
    return inboxOf(workspaceId);
  }

  /// The document [id] of [inbox] as it stands now.
  static InboxDocument _documentIn(DemoLinkedInbox inbox, String id) =>
      inbox.standing(inbox.documents.where((d) => d.id == id).firstOrNull ?? (throw _unknown));

  /// Whether the purchase [purchaseId] keeps its invoice from being refused: one that ended does not.
  static bool _isHeld(DemoLinkedInbox inbox, String? purchaseId) {
    if (purchaseId == null) return false;
    final state = inbox.purchaseOf(purchaseId)?.state;
    return state != PurchaseState.rejected.name && state != PurchaseState.cancelled.name;
  }

  /// Since when the supplier of [entryId] is told of its refusal; null where it is not, and once either link has ended.
  DateTime? _toldSince(String entryId) {
    final sent = _sent[entryId];
    if (sent == null || linkOf(sent.buyer, sent.linkId)?.state != BillingPartyLinkState.confirmed) return null;
    return customerLinked(sent.seller, sent.buyer) ? _since[sent.linkId] : null;
  }

  /// Whether the seller may read that nobody opened [invoiceId], which was delivered [at] this moment.
  bool _isUnopened(String invoiceId, DateTime at) {
    for (final MapEntry(key: entryId, value: sent) in _sent.entries) {
      if (sent.invoiceId != invoiceId) continue;
      final since = _toldSince(entryId);
      if (since == null || since.isAfter(at) || _opened.contains(entryId)) return false;
      return _documentIn(inboxOf(sent.buyer), entryId).status == InboxStatus.received;
    }
    return false;
  }
}
