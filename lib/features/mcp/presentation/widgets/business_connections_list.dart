// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business that moves connects again, for its owner, on both servers: before the move what it will be, after it what is there.
// Nothing here is ticked by hand; each line leads to the page where the connection is made.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/business_connections.dart';
import '../../providers/business_connections_providers.dart';
import 'business_connections_words.dart';

/// The list, the first run and the late payments; nothing on a server that keeps no such list.
class BusinessConnectionsList extends ConsumerWidget {
  const BusinessConnectionsList(this.workspaceId, {super.key});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void readAgain() => ref.read(readConnectionsAgainProvider)(workspaceId);
    return AsyncReadBody<BusinessConnections?>.part(
      value: ref.watch(businessConnectionsProvider(workspaceId)),
      onRetry: readAgain,
      retryKey: const ValueKey('move-connections-retry'),
      refusal: (error) => knownRefusalText(context.l10n, error),
      data: (read) => read == null
          ? const SizedBox.shrink()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: AppSpacing.lg),
                _Connections(read, onBack: readAgain),
                if (read.firstRun case final run?) _Run(run, read),
                if (read.late.isNotEmpty) _Late(read.late),
              ],
            ),
    );
  }
}

/// The connections of [read] in their groups; [onBack] reads again when the person returns from a page.
class _Connections extends StatelessWidget {
  const _Connections(this.read, {required this.onBack});

  final BusinessConnections read;
  final VoidCallback onBack;

  /// Opens the page of [kind].
  Future<void> _open(BuildContext context, ConnectionKind kind) async {
    await context.push<void>(connectionPage(kind));
    if (context.mounted) onBack();
  }

  /// Whether [one] is there again, in words.
  String _state(AppLocalizations l10n, BusinessConnection one) => one.again
      ? l10n.moveConnAgain
      : (one.now ?? 0) == 0
      ? l10n.moveConnWaits
      : l10n.moveConnPart(one.now!, one.had);

  /// One connection: its name and state, what to do, and the way there while it waits.
  Widget _line(BuildContext context, BusinessConnection one) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final name = connectionKindName(l10n, one.kind);
    return Padding(
      key: ValueKey('move-connection-${one.kind.wire}${one.name}'),
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(one.name.isEmpty ? name : l10n.labelWithValue(name, one.name), style: theme.textTheme.titleSmall),
          if (read.arrived) Text(_state(l10n, one), style: theme.textTheme.labelLarge),
          if (!read.arrived || !one.again) Text(connectionKindDo(l10n, one.kind)),
          if (read.arrived && !read.atRest && !one.again)
            TextButton(
              key: ValueKey('move-connection-open-${one.kind.wire}'),
              onPressed: () => _open(context, one.kind),
              child: Text(l10n.moveConnOpen(name)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeading(read.arrived ? l10n.moveConnTitleArrived : l10n.moveConnTitleLeaving),
        if (!read.known)
          Text(l10n.moveConnUnknown, key: const ValueKey('move-connections-unknown'))
        else if (read.connections.isEmpty)
          Text(l10n.moveConnNone, key: const ValueKey('move-connections-none'))
        else ...[
          Text(read.arrived ? l10n.moveConnIntroArrived : l10n.moveConnIntroLeaving),
          if (read.arrived && read.atRest) Text(l10n.moveConnAtRest, key: const ValueKey('move-connections-at-rest')),
          for (final group in ConnectionGroup.values)
            if (read.connections.where((c) => c.kind.group == group).toList() case final ones when ones.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Text(connectionGroupName(l10n, group), style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppSpacing.xs),
              for (final one in ones) _line(context, one),
            ],
        ],
      ],
    );
  }
}

/// What the jobs do first, and which connections of [read] they wait for.
class _Run extends StatelessWidget {
  const _Run(this.run, this.read);

  final FirstRun run;
  final BusinessConnections read;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final waiting = {for (final c in read.connections) if (!c.again) connectionKindName(l10n, c.kind)};
    return Column(
      key: const ValueKey('move-first-run'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.lg),
        SectionHeading(l10n.moveRunTitle),
        Text(l10n.moveRunCounts(run.invoices, run.reminders, run.entries)),
        if (waiting.isNotEmpty) Text(l10n.moveRunWaits(waiting.join(', '))),
      ],
    );
  }
}

/// The payments a provider still reported here.
class _Late extends StatelessWidget {
  const _Late(this.late);

  final List<LatePayment> late;

  /// What arrived.
  String _kind(AppLocalizations l10n, LateKind kind) => switch (kind) {
    LateKind.payment => l10n.eventTypePayment,
    LateKind.refund => l10n.eventTypeRefund,
    LateKind.chargeback => l10n.moveLateChargeback,
    LateKind.payout => l10n.moveLatePayout,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return Column(
      key: const ValueKey('move-late'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpacing.lg),
        SectionHeading(l10n.moveLateTitle),
        Text(l10n.moveLateIntro),
        for (final one in late) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(l10n.moveLateLine(_kind(l10n, one.kind), one.number, one.provider, format.date(one.day))),
          Text(one.byItself ? l10n.moveLateByItself : l10n.moveLateCompare),
        ],
      ],
    );
  }
}
