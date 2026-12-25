// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of fees and fee statements, as the desk and the teacher read them.
import '../../../core/i18n/app_format.dart';
import '../../../core/trace/refusal_text.dart' show knownRefusalText;
import '../../../core/ui/kit/status_chip.dart' show StatusTone;
import '../../../l10n/app_localizations.dart';
import '../application/session_fee_commands.dart';
import '../domain/session_fee_rules.dart';
import '../domain/session_fee_statements.dart';
import '../domain/session_fee_worth.dart';

/// How the fees of a month stand.
String feeStandingWord(AppLocalizations l10n, FeeStanding standing) =>
    switch (standing) {
      FeeStanding.none => l10n.sessionFeeStandingNone,
      FeeStanding.proposed => l10n.sessionFeeStandingProposed,
      FeeStanding.nothingOwed => l10n.sessionFeeStandingNothingOwed,
      FeeStanding.awaitingInvoice => l10n.sessionFeeStandingAwaiting,
      FeeStanding.toApprove => l10n.sessionFeeStandingToApprove,
      FeeStanding.approved => l10n.sessionFeeStandingApproved,
      FeeStanding.rejected => l10n.sessionFeeStandingRejected,
    };

/// The tone of [standing]: a rejected bill asks for somebody, a settled one for nobody.
StatusTone feeStandingTone(FeeStanding standing) => switch (standing) {
  FeeStanding.none => StatusTone.neutral,
  FeeStanding.proposed ||
  FeeStanding.awaitingInvoice ||
  FeeStanding.toApprove => StatusTone.info,
  FeeStanding.nothingOwed || FeeStanding.approved => StatusTone.ok,
  FeeStanding.rejected => StatusTone.due,
};

/// What a fee is counted by, as a choice.
String feeBasisWord(AppLocalizations l10n, FeeBasis basis) => switch (basis) {
  FeeBasis.session => l10n.sessionFeeBasisSession,
  FeeBasis.hour => l10n.sessionFeeBasisHour,
  FeeBasis.share => l10n.sessionFeeBasisShare,
};

/// The share of [points] hundredths of a percent, with the percent sign of the locale.
String feeShareText(AppFormat format, int points) => format.ratePercent(points / 100);

/// [gaps] by their names, as one list.
String feeWorthGapWords(AppLocalizations l10n, List<FeeWorthGap> gaps) => [
  for (final gap in gaps)
    switch (gap) {
      FeeWorthGap.toPay => l10n.sessionFeeGapToPay,
      FeeWorthGap.notInvoiced => l10n.sessionFeeGapNotInvoiced,
      FeeWorthGap.membership => l10n.sessionFeeGapMembership,
      FeeWorthGap.otherCurrency => l10n.sessionFeeGapCurrency,
      FeeWorthGap.unreadable => l10n.sessionFeeGapUnreadable,
      FeeWorthGap.other => l10n.sessionFeeGapOther,
    },
].join(', ');

/// The rate [minor] with what it is counted by, or the share of [sharePoints]; the amount alone for a basis this app does
/// not know.
String feeRateWords(
  AppLocalizations l10n,
  AppFormat format,
  int minor,
  String currency,
  FeeBasis? basis, {
  int? sharePoints,
}) {
  final amount = format.money(minor, currency: currency);
  return switch (basis) {
    FeeBasis.session => l10n.sessionFeePerSession(amount),
    FeeBasis.hour => l10n.sessionFeePerHour(amount),
    FeeBasis.share => l10n.sessionFeeShare(feeShareText(format, sharePoints ?? 0)),
    null => amount,
  };
}

/// The name of a line: the day and the service of a session, or what an adjustment or a correction is for.
String feeLineName(
  AppLocalizations l10n,
  AppFormat format,
  SessionFeeLine line,
) => [
  if (line.kind == FeeLineKind.session && line.day != null)
    format.calendarDay(line.day!),
  if (line.label case final label?) label else ?line.serviceName,
].join(' · ');

/// What a line says below its name: the length, who came and the rate of a session, or the share with the worth it is of; what a line by hand is.
String feeLineDetail(
  AppLocalizations l10n,
  AppFormat format,
  SessionFeeLine line,
  String currency,
) => switch (line.kind) {
  FeeLineKind.correction when line.day != null => l10n.sessionFeeCorrection(
    format.calendarDay(line.day!),
  ),
  FeeLineKind.adjustment => l10n.sessionFeeAdjustment,
  FeeLineKind.session => [
    if (line.calledOff) l10n.sessionFeeCalledOff,
    if (line.minutes case final minutes?) l10n.sessionFeeMinutes(minutes),
    if (!line.calledOff && line.booked > 0)
      l10n.sessionFeeAttendance(line.attended, line.booked),
    if (line.lateCancelled > 0)
      l10n.sessionFeeLateCancelled(line.lateCancelled),
    if (line case SessionFeeLine(basis: FeeBasis.share, sharePoints: final share?, worthMinor: final worth?))
      l10n.sessionFeeShareOfWorth(feeShareText(format, share), format.money(worth, currency: currency))
    else if (line.rateMinor case final rate?)
      feeRateWords(l10n, format, rate, currency, line.basis, sharePoints: line.sharePoints),
    if (line.worthMissing.isNotEmpty) l10n.sessionFeeWorthWithout(feeWorthGapWords(l10n, line.worthMissing)),
  ].join(' · '),
  _ => '',
};

/// What a refused fee command says: the server's reason in the app's words.
String feeErrorText(AppLocalizations l10n, Object error) =>
    knownRefusalText(l10n, error) ?? l10n.sessionSaveFailed;

/// What the person is told of [outcome]; null when it was done, or when the page says what changed.
String? feeOutcomeText<T>(AppLocalizations l10n, FeeOutcome<T> outcome) =>
    switch (outcome) {
      FeeDone() || FeeMoved() => null,
      FeeRefused(:final error) => feeErrorText(l10n, error),
      FeeLost() => l10n.sessionFeeUnanswered,
    };
