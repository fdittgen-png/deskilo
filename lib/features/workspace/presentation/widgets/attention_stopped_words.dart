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
    AttentionAction.tellClassYourself => _noticeTitle(l10n, what, item.count),
    // the record of either is the year of its documents, the one the page has to show
    AttentionAction.deliverToAccountingAgain when what == StoppedKind.unclear =>
      item.number.isEmpty
          ? l10n.attentionStoppedUnclears(item.count, item.record ?? '')
          : l10n.attentionStoppedUnclear(item.number, item.record ?? ''),
    AttentionAction.deliverToAccountingAgain =>
      item.number.isEmpty
          ? l10n.attentionStoppedTransfers(item.count, item.record ?? '')
          : l10n.attentionStoppedTransfer(item.number, item.record ?? ''),
    _ => _refusedTitle(l10n, item.subject, item.business, item.count),
  };
}

/// What [server] refused, by the [subject] of the line, and what is left to do: ask and send again while its time lasts, after that
/// only ask.
String _refusedTitle(AppLocalizations l10n, String subject, String server, int count) => switch (subject) {
  refusedMemberships => l10n.attentionRefusedMembership(server, count),
  refusedEndedMemberships => l10n.attentionRefusedEndedMembership(server, count),
  refusedPastItsTime => l10n.attentionRefusedStatusLate(server, count),
  _ => l10n.attentionRefusedStatus(server, count),
};

/// Who is to be told of what by hand, by the kind of the notice that did not arrive.
String _noticeTitle(AppLocalizations l10n, StoppedKind? what, int count) => switch (what) {
  StoppedKind.passNotice => l10n.attentionStoppedPassNotice(count),
  StoppedKind.roomNotice => l10n.attentionStoppedRoomNotice(count),
  _ => l10n.attentionStoppedNotice(count),
};

/// The sentence of what one server [refused], as What needs you says it.
String refusedStatusTitle(AppLocalizations l10n, RefusedStatuses refused) =>
    _refusedTitle(l10n, refused.subject, refused.server, refused.count);
