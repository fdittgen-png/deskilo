// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the words of a link's state and of a link refusal, shared by the
// seller's dialog and the screen of the business asked.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart';
import '../../../../core/privacy/recording_privacy.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/trace/server_answer_text.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/billing_party_link_commands.dart';
import '../../domain/billing_party_link.dart';

String billingPartyLinkStateText(
  AppLocalizations l10n,
  BillingPartyLinkState state,
) => switch (state) {
  BillingPartyLinkState.requested => l10n.businessLinkStateRequested,
  BillingPartyLinkState.confirmed => l10n.businessLinkStateConfirmed,
  BillingPartyLinkState.refused => l10n.businessLinkStateRefused,
  BillingPartyLinkState.revoked => l10n.businessLinkStateRevoked,
};

/// The sentence of an outcome that did not succeed; null when it did. A lost answer is not a refusal: the link may be
/// saved.
String? billingPartyLinkProblemText<T>(
  AppLocalizations l10n,
  CommandOutcome<T> outcome,
) => switch (outcome) {
  CommandDone<T>() => null,
  CommandRefused<T>(:final refusal) => switch (billingPartyLinkRefusalKindOf(
    refusal,
  )) {
    BillingPartyLinkRefusalKind.notAllowed => l10n.businessLinkNotAllowed,
    BillingPartyLinkRefusalKind.unknownBusiness =>
      l10n.billingCustomerLinkTarget,
    BillingPartyLinkRefusalKind.unknown => l10n.businessLinkGone,
    BillingPartyLinkRefusalKind.alreadyDecided =>
      l10n.businessLinkAlreadyDecided,
    BillingPartyLinkRefusalKind.conflict => l10n.billingCustomerLinkConflict,
    null => causeUnknown(l10n, l10n.businessLinkFailed),
  },
  CommandHeld<T>() => causeUnknown(l10n, l10n.businessLinkFailed),
  CommandUnreached<T>(:final failure) => serverAnswerText(l10n, failure) ?? l10n.failureServerNoAnswer,
};

/// The record that the opposite direction of a link needs here.
enum OppositeRecord { supplier, customer }

/// What came of the opposite direction of a confirmed link with [business]: what was added here, or why nothing was. That
/// the link itself is confirmed is a sentence of its own before it.
String mirrorOutcomeText(AppLocalizations l10n, OppositeRecord record, String business, MirrorOutcome outcome) {
  final supplier = record == OppositeRecord.supplier;
  return switch (outcome.state) {
    MirrorState.none => l10n.linkedBusinessNothing,
    MirrorState.made => supplier ? l10n.linkedBusinessMadeSupplier(business) : l10n.linkedBusinessMadeCustomer(business),
    MirrorState.linked => supplier ? l10n.linkedBusinessLinkedSupplier : l10n.linkedBusinessLinkedCustomer,
    MirrorState.asked => l10n.linkedBusinessAskedBack(business),
    MirrorState.notMade => switch (outcome.reason) {
      MirrorReason.right => supplier ? l10n.linkedBusinessNoRightSupplier : l10n.linkedBusinessNoRightCustomer,
      MirrorReason.taxIdTaken => l10n.linkedBusinessTaxTaken,
      MirrorReason.unknownRecord => l10n.linkedBusinessUnknown,
      MirrorReason.ended => l10n.linkedBusinessEnded(business),
      MirrorReason.linkedElsewhere => l10n.linkedBusinessElsewhere,
      MirrorReason.refused || null => l10n.linkedBusinessRefused,
    },
  };
}

/// Where a live link stands: with whom and since when once it is confirmed, else its state and the day it was asked.
/// [day] writes a date as the person reads it.
String liveLinkText(
  AppLocalizations l10n,
  String Function(DateTime) day, {
  required BillingPartyLinkState state,
  required String business,
  required DateTime requestedAt,
  required DateTime? decidedAt,
}) => switch (state) {
  BillingPartyLinkState.confirmed when business.isEmpty => l10n.linkedBusinessTitle,
  BillingPartyLinkState.confirmed when decidedAt == null => l10n.linkedBusinessWith(business),
  BillingPartyLinkState.confirmed => l10n.linkedBusinessSince(business, day(decidedAt!)),
  _ => '${billingPartyLinkStateText(l10n, state)} · ${l10n.businessLinkAskedOn(day(requestedAt))}',
};

/// [real] as the pages show it: the invented name of [key] while the app is being filmed.
String filmedName(WidgetRef ref, String key, String real) =>
    ref.watch(recordingPrivacyProvider) ? recordingName(key, real) : real;

/// The words of a read that was refused, for [AsyncReadBody.refusal]; null
/// for a failure that is not a refusal (the banner words it by its kind).
String? billingPartyLinkReadRefusalText(AppLocalizations l10n, Object error) =>
    isBillingPartyLinkRefusal(error) ? l10n.businessLinkNotAllowed : null;
