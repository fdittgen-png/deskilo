// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The answer to a link this business asked for, or an opposite link made later: a notice that tells, and asks nothing.
import 'package:deskilo/l10n/app_localizations.dart';

import '../domain/workspace_event.dart';

/// "Customer link request: Confirmed", for the notice of an answer; null for the notice that asks for one.
String? linkAnswerLine(AppLocalizations l10n, WorkspaceEvent event) => switch (event.payload['answer']) {
  'confirmed' => '${_kindOf(l10n, event)}: ${l10n.businessLinkStateConfirmed}',
  'refused' => '${_kindOf(l10n, event)}: ${l10n.businessLinkStateRefused}',
  _ => null,
};

/// Which kind of link was answered.
String _kindOf(AppLocalizations l10n, WorkspaceEvent event) => event.type == EventType.partyLinkRequested
    ? l10n.eventTypePartyLinkRequested
    : l10n.eventTypeBillingPartyLinkRequested;

/// The list that holds the record whose link was answered; null for every other link notice, which opens the links asked
/// of this business.
String? linkAnswerDestination(WorkspaceEvent event) => switch (event.payload['subject_kind']) {
  'customer' => '/money/customers',
  'supplier' => '/money/suppliers',
  'teacher' => '/sessions/practitioners',
  _ => null,
};
