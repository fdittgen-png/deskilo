// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../../l10n/app_localizations.dart';
import '../../domain/credit_note_goods.dart';

/// What the person reads below the [goods] of a credit note to cancel, for the [answers] given so far: which closed orders
/// open again, what can be sent again and what can only be credited anew. Of a line that went out again nothing is said, and
/// an order is named before its line is answered, since the answer decides about it.
List<String> creditGoodsHints(AppLocalizations l10n, List<GoodsOfCreditNote> goods, CreditGoodsAnswers answers) {
  final open = [for (final g in goods) if (answers[g.lineId] != CreditGoodsWhere.gone) g];
  final creditOnly = [for (final g in open) if (!g.mayGoAgain) g.name];
  return [
    for (final order in {for (final g in open) ?g.closedOrder}) l10n.creditVoidGoodsOrderClosed(order),
    if (open.any((g) => g.mayGoAgain && answers[g.lineId] == CreditGoodsWhere.here)) l10n.creditVoidGoodsAgain,
    // beside goods that may go again, the sentence names the ones it is about
    if (creditOnly.isNotEmpty && creditOnly.length == goods.length)
      l10n.creditVoidGoodsCreditOnly
    else if (creditOnly.isNotEmpty)
      l10n.creditVoidGoodsCreditOnlyOf(creditOnly.toSet().join(', ')),
  ];
}
