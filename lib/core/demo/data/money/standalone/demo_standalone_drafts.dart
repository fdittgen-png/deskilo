// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4165 / #4718 -- a standalone invoice before its number: a draft saved under a revision that guards a stale edit,
// its preview, and the goods line an issued invoice's draft named (#4561).
import 'demo_rental_lines.dart';
import 'demo_standalone_book.dart';
import 'demo_standalone_domain.dart';

class DemoStandaloneDrafts {
  DemoStandaloneDrafts(this._b);

  final DemoStandaloneBook _b;

  StandaloneSaved save(StandaloneDraft draft) {
    final id = draft.draftId ?? _b.nextDraftId();
    final old = _b.drafts[id];
    if (draft.draftId != null) {
      if (old == null) throw _b.refused('draft_unknown');
      if (old.invoiceId != null) throw _b.refused('draft_closed');
      if (old.revision != draft.revision) throw _b.refused('draft_stale');
    }
    final rental = demoRentalLines(_b.rentals?.call(), draft.subjectMemberId, draft.lines);
    if (rental.missing.isNotEmpty) throw _b.refused(rental.missing.join(','));
    final lines = [
      for (final (i, l) in rental.lines.indexed)
        if (l.lineId != null) l else l.withLineId('demo-line-$id-$i'),
    ];
    final revision = (old?.revision ?? 0) + 1;
    _b.drafts[id] = (
      draft: StandaloneDraft(
        draftId: id,
        revision: revision,
        subjectMemberId: draft.subjectMemberId,
        serviceDate: draft.serviceDate,
        dueOn: draft.dueOn,
        buyerReference: draft.buyerReference,
        purchaseOrder: draft.purchaseOrder,
        lines: lines,
        terms: draft.terms,
        paymentMethod: draft.paymentMethod,
      ),
      revision: revision,
      invoiceId: null,
    );
    return StandaloneSaved(draftId: id, revision: revision, lines: lines);
  }

  PreviewedDocument preview(String workspaceId, String draftId, int revision) {
    final d = _b.drafts[draftId];
    if (d == null) return const PreviewedDocument(missing: ['draft_unknown']);
    if (d.revision != revision) {
      return const PreviewedDocument(missing: ['draft_stale']);
    }
    final built = _b.build(workspaceId, draftId);
    return PreviewedDocument.fromJson({
      'missing': built.missing,
      'preview': built.preview,
    });
  }

  /// #4561 -- the item and unit of an issued invoice's goods line, as its draft named them; null for another line.
  ({String itemId, String unitCode})? goodsLineOf(
    String invoiceId,
    String lineId,
  ) {
    for (final d in _b.drafts.values) {
      if (d.invoiceId != invoiceId) continue;
      for (final l in d.draft.lines) {
        if (l.lineId == lineId && l.supply == 'goods' && l.itemId != null) {
          return (itemId: l.itemId!, unitCode: l.unitCode);
        }
      }
    }
    return null;
  }
}
