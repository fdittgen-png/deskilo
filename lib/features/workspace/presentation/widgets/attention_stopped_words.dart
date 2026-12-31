// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sentences of What needs you for work that stopped halfway outside DesKilo: what happened, what it means, what to do.
import '../../../../core/i18n/app_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/attention.dart';
import '../../domain/stopped_outside.dart';

/// The sentence of [item], a line of work that stopped outside; [format] writes its amount.
String attentionStoppedTitle(AppLocalizations l10n, Attention item, AppFormat format) {
  final amount = switch (item.owed) {
    final sum? => format.money(sum.minor, currency: sum.currency),
    null => '',
  };
  final what = StoppedKind.values.asNameMap()[item.subject];
  return switch (item.action) {
    AttentionAction.answerCardPayment => l10n.attentionStoppedCard(amount),
    AttentionAction.checkSaleSignature =>
      what == StoppedKind.left ? l10n.attentionStoppedSignatureLeft(amount) : l10n.attentionStoppedSignature(amount),
    AttentionAction.sayWhetherMailArrived => switch (what) {
      StoppedKind.reminder => l10n.attentionStoppedReminder(item.number, amount),
      StoppedKind.order => l10n.attentionStoppedOrder(item.number),
      _ => l10n.attentionStoppedInvoice(item.number, amount),
    },
    AttentionAction.tellClassYourself => l10n.attentionStoppedNotice(item.count),
    AttentionAction.deliverToAccountingAgain =>
      item.number.isEmpty ? l10n.attentionStoppedTransfers(item.count) : l10n.attentionStoppedTransfer(item.number),
    _ => refusedStatusTitle(l10n, item.business, item.count, again: item.subject != refusedPastItsTime),
  };
}

/// What [server] refused, and what is left to do: ask and send again while [again], after that only ask.
String refusedStatusTitle(AppLocalizations l10n, String server, int count, {required bool again}) =>
    again ? l10n.attentionRefusedStatus(server, count) : l10n.attentionRefusedStatusLate(server, count);
