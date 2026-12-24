// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the holds on client records and the policies for them say in the reader's language. A refusal says what became of
// the hold or the record; a word of a newer server is worded neutrally.
import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart';
import '../../../../core/trace/server_answer_text.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/client_record_hold_commands.dart';
import '../../domain/client_record_disposal.dart';
import '../../domain/client_record_holds.dart';

/// Why nothing was placed, released or named.
String holdRefusalText(AppLocalizations l10n, HoldRefusal refusal) => switch (refusal) {
  HoldRefusal.closed => l10n.clientRecordsClosed,
  HoldRefusal.reason => l10n.clientRecordExportReasonRequired,
  HoldRefusal.recordGone => l10n.recordHoldRecordGone,
  HoldRefusal.inPlace => l10n.recordHoldInPlace,
  HoldRefusal.released => l10n.recordHoldReleased,
  HoldRefusal.changed => l10n.recordPolicyChanged,
  HoldRefusal.erasing => l10n.recordPolicyErasing,
  HoldRefusal.policy => l10n.recordPolicyRefused,
  HoldRefusal.other => causeUnknown(l10n, l10n.failureNothingSaved),
};

/// The sentence for a command that did not complete; null when it did.
String? holdOutcomeText(AppLocalizations l10n, CommandOutcome<Object?> outcome) => switch (outcome) {
  CommandDone() || CommandHeld() => null,
  CommandUnreached(:final failure) => serverAnswerText(l10n, failure) ?? l10n.recordHoldNotReached,
  CommandRefused() => holdRefusalText(l10n, ClientRecordHoldCommands.refusalOf(outcome) ?? HoldRefusal.other),
};

/// What [policy] does: how long it keeps a record, and what happens at the end.
String policyTermsText(AppLocalizations l10n, NamablePolicy policy) => [
  l10n.recordPolicyMonths(policy.periodMonths),
  switch (policy.action) {
    DisposalAction.anonymise => l10n.recordPolicyEndAnonymise,
    DisposalAction.erase => l10n.recordPolicyEndErase,
    DisposalAction.archive => l10n.recordPolicyEndArchive,
    DisposalAction.unknown => l10n.recordDisposalWillOther,
  },
].join(' · ');
