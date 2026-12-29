// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../../l10n/app_localizations.dart';
import '../../domain/credit_note_goods.dart';

/// What the person reads at the line [goods] of a credit note to cancel before it is answered: that its closed order opens
/// again, or that it can only be credited anew; null where there is nothing to say.
String? creditGoodsLineHint(AppLocalizations l10n, GoodsOfCreditNote goods) => switch (goods) {
  GoodsOfCreditNote(mayGoAgain: false) => l10n.creditVoidGoodsCreditOnly,
  GoodsOfCreditNote(:final closedOrder?) => l10n.creditVoidGoodsOrderClosed(closedOrder),
  _ => null,
};

/// What stands once below all the [goods]: what follows for those that stay here by the [answers] given so far.
List<String> creditGoodsHints(AppLocalizations l10n, List<GoodsOfCreditNote> goods, CreditGoodsAnswers answers) => [
  if (goods.any((g) => g.mayGoAgain && answers[g.lineId] == CreditGoodsWhere.here)) l10n.creditVoidGoodsAgain,
];
