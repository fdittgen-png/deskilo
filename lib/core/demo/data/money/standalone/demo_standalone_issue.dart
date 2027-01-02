// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4165 / #4718 -- a draft issued as an invoice, as the server issues it: once under its request id (a replay answers
// the same invoice), numbered from the invoice series, with the named terms frozen first (#4715), the goods taken
// out of the store and each line's track IDs kept unless they leave on deliveries (#4433, #4436, #4561).
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../demo_money.dart';
import '../demo_frozen_terms.dart';
import '../demo_issuing.dart';
import 'demo_invoice_goods.dart';
import 'demo_standalone_book.dart';
import 'demo_standalone_domain.dart';
import 'demo_standalone_rules.dart';

class DemoStandaloneIssue {
  DemoStandaloneIssue(this._b);

  final DemoStandaloneBook _b;

  DemoMoney get _m => _b.money;

  /// The invoice issued before under [key], answered again.
  StandaloneIssued? replay(String key) {
    final known = _m.invoiceReceipts[key];
    if (known == null) return null;
    final number = _m.invoices.firstWhere((i) => i.id == known).number;
    return StandaloneIssued(invoiceId: known, number: number, replayed: true);
  }

  Future<StandaloneIssued> issue(
    String workspaceId, {
    required String draftId,
    required int revision,
    required String requestId,
  }) async {
    final key = '$workspaceId|$requestId';
    if (replay(key) case final known?) return known;
    final d = _b.drafts[draftId];
    if (d == null) throw _b.refused('draft_unknown');
    if (d.revision != revision) throw _b.refused('draft_stale');
    if (d.invoiceId != null) throw _b.refused('draft_closed');
    // #4715: wait only for a named profile (`goods` is shared)
    final named = d.draft.terms?.profileId;
    final terms = named == null ? null : await demoNamedTermsOf(_b.business, workspaceId, named, _b.namedTerms);
    // an invoice of the seed was issued before the visit, and keeps the paper it had
    final frozen = terms == null && requestId.startsWith(demoSeedRequest)
        ? null
        : _b.frozenFacts(workspaceId, d.draft.subjectMemberId, terms: terms);
    final built = _b.build(workspaceId, draftId);
    if (built.missing.isNotEmpty) throw _b.refused(built.missing.join(','));
    final p = built.preview!;
    final id = 'inv-${_m.nextInvoiceId++}';
    final invoiceLines = [
      for (final l in p['lines']! as List) invoiceLineFromSnapshot(l as Map),
    ];
    // #4433, #4436 -- the goods leave the store, and what each line took is frozen with the invoice
    // goods the customer already has are not delivered once more: they come to the store and leave with this invoice
    final again = _b.goodsAgain(draftId);
    if (again != null) {
      await again();
    } else if (_b.goodsOnDelivery()) {
      _b.onDelivery.add(id);
    }
    final sold = _b.onDelivery.contains(id)
        ? const <DemoSoldLine>[]
        : demoSoldLines(d.draft.lines, _b.goods);
    final took = sold.isEmpty
        ? const <int, List<LineTrack>>{}
        : await _b.goods!.sellOnInvoice(id, sold);
    // #4880 -- drawn from the space's one series once nothing can refuse the issue: no hole
    final number = demoDrawNumber(_m, 'invoice');
    _m.invoices.insert(
      0,
      _invoice(workspaceId, d.draft, (
        id: id,
        number: number,
        lines: invoiceLines,
        took: took,
        totalCents: p['total_cents']! as int,
        frozen: frozen,
        term: _b.abroad.termOfInvoice(workspaceId, draftId, d.draft.subjectMemberId, d.draft.lines),
      )),
    );
    _b.drafts[draftId] = (draft: d.draft, revision: d.revision, invoiceId: id);
    _b.abroad.issued(workspaceId, draftId, id, d.draft.subjectMemberId, d.draft.lines);
    _m.invoiceReceipts[key] = id;
    return StandaloneIssued(invoiceId: id, number: number, replayed: false);
  }

  /// The invoice [draft] becomes, as the server freezes it at issue, with what the issue settled.
  Invoice _invoice(
    String workspaceId,
    StandaloneDraft draft,
    _Settled settled,
  ) {
    final (:id, :number, :lines, :took, :totalCents, :frozen, :term) = settled;
    final buyer =
        _m.invoiceQueries.buyers.named(draft.subjectMemberId) ??
        (name: draft.subjectMemberId, address: '');
    final locale = _b.frozenLocale(workspaceId, draft.subjectMemberId);
    final seller = demoIssuerOf(_m); // #4833 the space's own row and the person acting
    return Invoice(
      id: id,
      workspaceId: workspaceId,
      memberId: draft.subjectMemberId,
      number: number,
      issuedAt: _m.clock(),
      title: draft.serviceDay,
      lines: lines,
      lineTracks: {
        for (final MapEntry(:key, :value) in took.entries)
          if (lines[key - 1].commercialLineId case final lineId?
              when value.isNotEmpty)
            lineId: value,
      },
      totalCents: totalCents,
      currency: _b.currency,
      memberName: buyer.name,
      memberAddress: buyer.address,
      workspaceName: seller.name,
      workspaceAddress: seller.address,
      issuerName: demoIssuedBy(_m, buyer: buyer.name),
      signature: 'f' * 64,
      keepsOriginal: true,
      source: 'standalone',
      // what the server freezes at issue: the breakdown per rate and the due date (invoice_maturities, document_term)
      vatTotals: demoVatTotalsOf(lines),
      dueOn: draft.dueOn,
      maturityBasis: 'document_term',
      legalSnapshot: frozen,
      paymentMethod: draft.paymentMethod,
      deliveryTerm: term,
      documentLanguage: locale?.language,
      formatLocale: locale?.formatLocale,
    );
  }
}

/// What an issue settled before its invoice is written: the id and number, the frozen lines with the track IDs each
/// took, the total, the frozen terms and the delivery term (empty for none).
typedef _Settled = ({
  String id,
  String number,
  List<InvoiceLine> lines,
  Map<int, List<LineTrack>> took,
  int totalCents,
  Map<String, Object?>? frozen,
  String term,
});
