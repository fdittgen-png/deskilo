// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words a purchase's terms and a withdrawal notice are read in, the same for the person and the business. They say
// what the app does and what happened, and claim nothing else.
import '../../../../core/i18n/app_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/withdrawal_notices.dart';

/// What is said before the sale of a pass; null where the server says nothing.
String? withdrawalBeforeSale(AppLocalizations l, AppFormat format, WithdrawalTerms terms) => switch (terms) {
  WithdrawalTerms(state: WithdrawalTermsState.open, :final until?) => l.withdrawBeforeOpen(format.calendarDay(until)),
  WithdrawalTerms(state: WithdrawalTermsState.none) => l.withdrawBeforeNone,
  WithdrawalTerms(state: WithdrawalTermsState.excepted) => l.withdrawBeforeDated,
  _ => null,
};

/// What is said of a pass already bought, no notice sent yet.
String? withdrawalOfPurchase(AppLocalizations l, AppFormat format, BoughtPass pass) => switch (pass.terms) {
  WithdrawalTerms(state: WithdrawalTermsState.open, :final until?) => pass.canSend
      ? l.withdrawUntil(format.calendarDay(until))
      : l.withdrawOver(format.calendarDay(until)),
  WithdrawalTerms(state: WithdrawalTermsState.none) => l.withdrawNoPeriod,
  WithdrawalTerms(state: WithdrawalTermsState.excepted) => l.withdrawDated,
  _ => null,
};

/// The acknowledgement of [n]: what was received and when, what went back, and what is still open.
List<String> withdrawalLines(AppLocalizations l, AppFormat format, WithdrawalNotice n) => [
  l.withdrawReceived(format.date(n.receivedAt), format.time(n.receivedAt), n.pass, n.number),
  if (n.statement.isNotEmpty) l.withdrawStatement(n.statement),
  if (n.givenBack > 0) l.withdrawGivenBack(n.givenBack),
  if (n.used > 0) l.withdrawUsed(n.used),
  if (n.creditMinor case final minor?) l.withdrawCredited(format.money(minor, currency: n.currency), n.creditNumber),
  ?_stands(l, n),
];

/// Where [n] stands; a step this app does not know reads as nothing more to say.
String? _stands(AppLocalizations l, WithdrawalNotice n) => switch (n.state) {
  WithdrawalState.toDecide => l.withdrawToDecide,
  WithdrawalState.creditOpen => l.withdrawCreditOpen,
  WithdrawalState.refundOpen => l.withdrawRefundOpen,
  WithdrawalState.declined => l.withdrawDeclined(n.note),
  WithdrawalState.settled => switch (n.lastStep) {
    WithdrawalStep.refunded => l.withdrawRefunded,
    WithdrawalStep.keptAsCredit => l.withdrawKept,
    WithdrawalStep.nothingDue => l.withdrawNothingDue,
    WithdrawalStep.released => l.withdrawReleased,
    WithdrawalStep.byHand => l.withdrawByHand(n.note),
    WithdrawalStep.other => null,
  },
  WithdrawalState.unknown => null,
};

/// Why the credit of [n] is open, for whoever settles it; null while none is.
String? withdrawalReason(AppLocalizations l, WithdrawalNotice n) => switch (n.reason) {
  WithdrawalReason.failed => l.withdrawReasonFailed,
  WithdrawalReason.membershipUsed => l.withdrawReasonMembership,
  WithdrawalReason.creditedBefore => l.withdrawReasonCredited,
  WithdrawalReason.none => null,
};
