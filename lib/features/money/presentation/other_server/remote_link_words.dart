// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a connection with a business on another server: where it stands, what a refused step means, and the card with
// what the other server says of the business. It says "received from", because a message proves only which server sent it.
import 'package:flutter/material.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/failure/problem_report.dart' show causeUnknown;
import '../../../../core/i18n/country_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/server_answer_text.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/remote_link.dart';

/// Where [link] stands, in plain words.
String remoteLinkStateText(AppLocalizations l10n, RemoteLinkState state) => switch (state) {
  RemoteLinkState.waitingUs => l10n.otherServerWaitingUs,
  RemoteLinkState.waitingThem => l10n.otherServerWaitingThem,
  RemoteLinkState.active => l10n.otherServerActive,
  RemoteLinkState.pausedUs => l10n.otherServerPausedUs,
  RemoteLinkState.pausedThem => l10n.otherServerPausedThem,
  RemoteLinkState.ended => l10n.otherServerEnded,
};

/// Why [outcome] did not happen; null when it did.
String? remoteLinkProblem<T>(AppLocalizations l10n, CommandOutcome<T> outcome) => switch (outcome) {
  CommandDone() => null,
  CommandRefused(:final refusal) => knownRefusalText(l10n, refusal) ?? causeUnknown(l10n, l10n.otherServerNotDone),
  CommandUnreached(:final failure) => serverAnswerText(l10n, failure) ?? l10n.failureServerNoAnswer,
  _ => causeUnknown(l10n, l10n.otherServerNotDone),
};

/// What a person does about a message that did not arrive for the reason [attention].
String remoteLinkAttentionText(AppLocalizations l10n, RemoteLinkTrouble attention) => switch (attention) {
  RemoteLinkTrouble.undelivered => l10n.otherServerNotArrivedSilent,
  RemoteLinkTrouble.refused => l10n.otherServerNotArrivedRefused,
};

/// Says that an order waits because [business] is on another server now.
class PartnerMovedNote extends StatelessWidget {
  const PartnerMovedNote(this.business, {super.key});

  final String business;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: Text(context.l10n.partnerMovedOrderWaits(business), key: const ValueKey('remote-order-partner-moved')),
  );
}

/// The labels of what differs between two readings of the same business.
List<String> changedDetails(AppLocalizations l10n, OtherBusiness before, OtherBusiness now) => [
  if (before.name != now.name) l10n.suppliersFieldName,
  if (before.country != now.country) l10n.workspaceCountryLabel,
  if (before.taxNumber != now.taxNumber) l10n.otherServerTax,
  if (before.server != now.server) l10n.backendServerTitle,
  if (before.isTest != now.isTest) l10n.otherServerKind,
];

/// What the server of the other business says of it, for a person who compares it before agreeing.
class OtherBusinessCard extends StatelessWidget {
  const OtherBusinessCard({super.key, required this.business, this.oldServer});

  final OtherBusiness business;

  /// The address until now, when the business has another server; it stands above the new one.
  final String? oldServer;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    String said(String? text) => text == null || text.isEmpty ? l10n.otherServerNotSaid : text;
    return Column(
      key: const ValueKey('other-business-card'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(l10n.otherServerFrom(business.serverName)),
        LabeledRow(label: l10n.suppliersFieldName, value: said(business.name)),
        LabeledRow(label: l10n.workspaceCountryLabel, value: said(switch (business.country) {
          final code? when code.isNotEmpty => localizedCountryName(l10n, code),
          _ => null,
        })),
        LabeledRow(label: l10n.otherServerTax, value: said(business.taxNumber)),
        LabeledRow(label: l10n.backendServerTitle, value: business.server),
        LabeledRow(label: l10n.otherServerKind, value: business.isTest ? l10n.otherServerTest : l10n.otherServerLive),
        if (oldServer case final old?) ...[
          const FormGap.small(),
          Text(l10n.otherServerMoved, style: Theme.of(context).textTheme.titleMedium),
          Text(l10n.otherServerOldAddress(old), key: const ValueKey('other-business-old-server')),
          Text(l10n.otherServerNewAddress(business.server), key: const ValueKey('other-business-new-server')),
        ],
        const FormGap.small(),
        Text(l10n.otherServerCheck, key: const ValueKey('other-business-check')),
      ],
    );
  }
}

/// The sentence of a step that was refused, read out when it appears.
class RemoteLinkProblem extends StatelessWidget {
  const RemoteLinkProblem(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: Semantics(
      liveRegion: true,
      child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.error)),
    ),
  );
}
