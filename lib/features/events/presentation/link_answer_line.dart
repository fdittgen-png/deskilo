// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The answer to a link this business asked for, or an opposite link made later: a notice that tells, and asks nothing.
import 'package:deskilo/l10n/app_localizations.dart';

import '../domain/link_answer_from_json.dart';
import '../domain/workspace_event.dart';

/// The kind of link and its answer, for the notice of an answer; null for the notice that asks for one.
String? linkAnswerLine(AppLocalizations l10n, WorkspaceEvent event) {
  final state = switch (linkAnswerOf(event)?.answer) {
    LinkAnswer.confirmed => l10n.businessLinkStateConfirmed,
    LinkAnswer.refused => l10n.businessLinkStateRefused,
    LinkAnswer.unknown || null => null,
  };
  if (state == null) return null;
  final kind = event.type == EventType.partyLinkRequested
      ? l10n.eventTypePartyLinkRequested
      : l10n.eventTypeBillingPartyLinkRequested;
  return l10n.labelWithValue(kind, state);
}

/// The list that holds the record whose link was answered; null for every other link notice, which opens the links asked
/// of this business.
String? linkAnswerDestination(WorkspaceEvent event) => switch (linkAnswerOf(event)?.link) {
  AnsweredLink.customer => '/money/customers',
  AnsweredLink.supplier => '/money/suppliers',
  AnsweredLink.teacher => '/sessions/practitioners',
  AnsweredLink.opposite || AnsweredLink.unknown || null => null,
};
