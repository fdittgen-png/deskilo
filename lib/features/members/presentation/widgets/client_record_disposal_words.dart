// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the disposal of client records says in the reader's language: of a record, of what will be done with it and why,
// and of what became of it. A word of a newer server is worded neutrally, never guessed.
import '../../../../core/privacy/recording_privacy.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/client_record.dart';
import '../../domain/client_record_disposal.dart';

/// The client of [record]: their name, an invented one while the app is [filmed], or that there is none left.
String disposalClientName(AppLocalizations l10n, DisposalRecord record, {required bool filmed}) => switch (record.memberName) {
  '' => l10n.recordDisposalNoName,
  final name when filmed => recordingName(record.memberId, name),
  final name => name,
};

/// The kind of [record] with the day it was created, [day] in words.
String disposalKindText(AppLocalizations l10n, DisposalRecord record, String day) => switch (record.category) {
  ClientRecordCategory.operational => l10n.recordDisposalKindOrdinary(day),
  ClientRecordCategory.sensitive => l10n.recordDisposalKindSensitive(day),
  ClientRecordCategory.unknown => l10n.recordDisposalKindOther(day),
};

/// What will be done with [due].
String disposalWillText(AppLocalizations l10n, DueRecord due) => switch (due.action) {
  _ when due.cause == DisposalCause.unknown => l10n.recordDisposalWillOther,
  DisposalAction.anonymise => l10n.recordDisposalWillAnonymise,
  DisposalAction.erase => l10n.recordDisposalWillErase,
  DisposalAction.archive => l10n.recordDisposalWillArchive,
  DisposalAction.unknown => l10n.recordDisposalWillOther,
};

/// Why a record is to review.
String disposalReviewText(AppLocalizations l10n, DisposalReviewReason reason) => switch (reason) {
  DisposalReviewReason.noPolicy => l10n.recordDisposalNoPolicy,
  DisposalReviewReason.policyRetired => l10n.recordDisposalPolicyRetired,
  DisposalReviewReason.policyNotInForce => l10n.recordDisposalPolicyNotInForce,
  DisposalReviewReason.policyChanged => l10n.recordDisposalPolicyChanged,
  DisposalReviewReason.noPeriod => l10n.recordDisposalNoPeriod,
  DisposalReviewReason.unknown => l10n.recordDisposalReviewOther,
};

/// What became of a record that was chosen.
String disposalResultText(AppLocalizations l10n, DisposalResult result) => switch (result) {
  DisposalDone(:final action) => switch (action) {
    DisposalAction.anonymise => l10n.recordDisposalDoneAnonymise,
    DisposalAction.erase => l10n.recordDisposalDoneErase,
    DisposalAction.archive => l10n.recordDisposalDoneArchive,
    DisposalAction.unknown => l10n.recordDisposalDoneOther,
  },
  DisposalLeftOut(:final reason) => switch (reason) {
    DisposalLeftOutReason.changed => l10n.recordDisposalLeftChanged,
    DisposalLeftOutReason.held => l10n.recordDisposalLeftHeld,
    DisposalLeftOutReason.notDue => l10n.recordDisposalLeftNotDue,
    DisposalLeftOutReason.toReview => l10n.recordDisposalLeftReview,
    DisposalLeftOutReason.gone => l10n.recordDisposalLeftGone,
    DisposalLeftOutReason.unknown => l10n.recordDisposalLeftOther,
  },
  DisposalFailed() => l10n.recordDisposalFailed,
  DisposalUntold() => l10n.recordDisposalUntold,
};
