// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../l10n/app_localizations.dart';
import '../../money/domain/credit_note_goods.dart';
import '../../money/domain/goods_with_customer.dart' show goodsAnswered;
import '../domain/workspace_event.dart';

/// What was said of the goods of an invoice or a credit note to cancel, as whoever approves it reads it; empty where nobody
/// was asked.
List<String> voidGoodsLines(AppLocalizations l10n, WorkspaceEvent event) {
  if (event.type != EventType.invoiceVoid) return const [];
  final (:back, :out) = goodsAnswered(event.payload);
  final (:here, :gone) = creditGoodsAnswered(event.payload);
  return [
    if (back > 0) l10n.eventVoidGoodsBack(back),
    if (out > 0) l10n.eventVoidGoodsOut(out),
    if (here > 0) l10n.eventVoidGoodsHere(here),
    if (gone > 0) l10n.eventVoidGoodsGone(gone),
  ];
}

/// The order that [event] says is open again; null for every other event. The server writes it as a second event beside the
/// cancellation of the credit note.
({String orderId, String number})? orderOpenAgainIn(WorkspaceEvent event) =>
    event.type == EventType.invoiceVoid ? orderOpenedAgain(event.payload) : null;
