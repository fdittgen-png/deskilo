// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import '../demo_answered_requests.dart';
import 'standalone/demo_standalone_book.dart';
import 'standalone/demo_standalone_credit.dart';
import 'standalone/demo_standalone_domain.dart';
import 'standalone/demo_standalone_drafts.dart';
import 'standalone/demo_standalone_issue.dart';

export 'standalone/demo_invoice_goods.dart' show DemoInvoiceGoods;

/// #4165 -- the standalone invoice commands in the demo, answered from one
/// space's in-memory money store as the server answers them (0820): exact
/// decimals, the rate of the business's own VAT rates, half away from zero
/// per line in the currency's minor unit, a revision that guards a stale edit,
/// and an issue that replays under its request id. #4433 -- a goods line sells
/// an item of the business's goods ledger ([goods]): the preview names a line
/// the main store cannot serve, and the issue moves the goods out.
///
/// #4718 -- a thin facade: the state and the space's settings live in DemoStandaloneBook, which it extends; the
/// drafts, the issue and the credit notes are units under standalone/, the pricing rules pure beside them.
class DemoStandaloneInvoiceCommands extends DemoStandaloneBook
    implements StandaloneInvoiceCommands {
  DemoStandaloneInvoiceCommands(super.money);

  late final _drafts = DemoStandaloneDrafts(this);
  late final _issue = DemoStandaloneIssue(this);
  late final _credit = DemoStandaloneCredit(this, _issue);

  @override
  Future<StandaloneSaved> saveDraft({
    required String workspaceId,
    required StandaloneDraft draft,
  }) async {
    final id = draft.draftId == null ? draft.requestId : null;
    final content = (workspaceId, jsonEncode(draft.toWire()));
    if (id != null) {
      if (_madeBy.answerTo(id, content) case final had?) return had;
    }
    final saved = _drafts.save(draft);
    return id == null ? saved : _madeBy.keep(id, content, saved);
  }

  /// The new drafts, by the request that made each.
  final _madeBy = DemoAnsweredRequests<StandaloneSaved>();

  /// The drafts for [memberId] that were not issued, by id.
  List<String> draftsOf(String memberId) => _drafts.of(memberId);

  /// Writes the draft [id] for [memberId], when two records are joined or separated.
  void moveDraft(String id, String memberId) => _drafts.move(id, memberId);

  /// How the draft [id] stands, to see whether it was used since.
  String draftStands(String id) => _drafts.stands(id);

  @override
  Future<PreviewedDocument> preview({
    required String workspaceId,
    required String draftId,
    required int revision,
  }) async => _drafts.preview(workspaceId, draftId, revision);

  @override
  Future<StandaloneIssued> issue({
    required String workspaceId,
    required String draftId,
    required int revision,
    required String requestId,
  }) => _issue.issue(
    workspaceId,
    draftId: draftId,
    revision: revision,
    requestId: requestId,
  );

  @override
  Future<StandaloneIssued> issueCreditNote({
    required String workspaceId,
    required String invoiceId,
    required String requestId,
    required List<({String lineId, String quantity})> lines,
    String? reason,
    CreditNoteGoods? goods,
  }) => _credit.issue(
    workspaceId,
    invoiceId: invoiceId,
    requestId: requestId,
    lines: lines,
    reason: reason,
    goods: goods,
  );

  @override
  Future<CreditNotePreview> previewCreditNote({
    required String workspaceId,
    required String invoiceId,
    required List<({String lineId, String quantity})> lines,
    CreditNoteGoods? goods,
  }) async => _credit.preview(
    workspaceId,
    invoiceId: invoiceId,
    lines: lines,
    goods: goods,
  );

  /// #4561 -- the item and unit of an issued invoice's goods line, as its draft named them; null for another line.
  ({String itemId, String unitCode})? goodsLineOf(
    String invoiceId,
    String lineId,
  ) => _drafts.goodsLineOf(invoiceId, lineId);
}
