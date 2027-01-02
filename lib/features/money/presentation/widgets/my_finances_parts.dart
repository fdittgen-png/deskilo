// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me › Finances, the pieces around the lists: the heading of test data, the
// hosts that did not answer, and where all of it was read.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/ui/me_kit/me_says.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../domain/finance_hosts.dart';
import '../../domain/finance_overview.dart';
import '../../providers/finance_overview_provider.dart';

/// The heading of the development documents: test data, never counted.
class FinancesDevSection extends StatelessWidget {
  const FinancesDevSection({super.key});

  @override
  Widget build(BuildContext context) {
    final text = context.l10n.financesDevSection;
    final tone = AppEnvironmentColors.developmentOf(Theme.of(context).brightness);
    return MeHeading(
      key: const ValueKey('finances-dev-section'),
      text,
      words: Row(
        spacing: MeSpace.s2,
        children: [
          Icon(Icons.science_outlined, size: MeSpace.s4, color: tone),
          Flexible(child: Text(text, style: TextStyle(color: tone))),
        ],
      ),
    );
  }
}

/// One notice per host whose documents could not be read: a host that did
/// not answer is named, never folded into an empty list, and what is shown
/// below is complete for the others. Its action reads that host again
/// (C6), not the whole overview.
class FinancesSourceBanners extends ConsumerWidget {
  const FinancesSourceBanners({super.key, required this.overview});

  /// Everything read, before any filter.
  final FinanceOverview overview;

  /// The connected hosts that did not answer.
  static Iterable<FinanceHost> _failed(FinanceOverview overview) => [
    for (final read in overview.hosts)
      if (read.status == FinanceHostStatus.failed) read.host,
  ];

  /// Whether a host did not answer.
  static bool says(FinanceOverview overview) =>
      overview.unavailableSources.isNotEmpty || _failed(overview).isNotEmpty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    FinanceOverviewComposer composer() => ref.read<FinanceOverviewComposer>(financeOverviewProvider.notifier);
    Widget notice(String? key, String text, VoidCallback again) => MeNotice(
      key: ValueKey<String>('finances-source-unavailable-$key'),
      text: text,
      action: l10n.commonRetry,
      onAction: again,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final host in _failed(overview))
          notice(
            host.installationId,
            l10n.financesSourceUnavailable(host.name),
            () => composer().retry(host.installationId),
          ),
        for (final source in overview.unavailableSources)
          notice(
            _hostOf(source),
            // #3682 — the list of my hosts unread is said as such.
            source == connectedHostsSource
                ? l10n.financesHostsUnavailable
                : l10n.financesSourceUnavailable(Uri.tryParse(source)?.host ?? source),
            () => unawaited(composer().retrySource(source)),
          ),
      ],
    );
  }
}

/// #2557 C4 — the coverage, quietly after the results: each host that
/// answered, with each of its workspaces and how many documents it returned,
/// and each one still being read. Each workspace states its own reading; one
/// host down never reads as "everything" (it is said over the results,
/// [FinancesSourceBanners]).
class FinancesCoverage extends StatelessWidget {
  const FinancesCoverage({super.key, required this.overview});

  /// Everything read, before any filter.
  final FinanceOverview overview;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // A source answers with the workspaces' own ids: its installation makes
    // them whole, as the documents carry them, so that two servers' equal
    // ids are neither named nor counted as one.
    final names = overview.workspaceNames;
    final counts = <String, int>{};
    for (final i in overview.invoices) {
      counts[i.networkId] = (counts[i.networkId] ?? 0) + 1;
    }
    String wholeId(String? installation, String id) => installation == null ? id : '$installation:$id';
    String answered(String host, String? installation, Set<String> workspaceIds) => [
          l10n.financesCoverageAnswered(host),
          if (workspaceIds.isEmpty)
            l10n.financesCoverageNoDocuments
          else
            for (final id in workspaceIds)
              l10n.financesCoverageWorkspace(
                names[wholeId(installation, id)] ?? id,
                counts[wholeId(installation, id)] ?? 0,
              ),
        ].join(' · ');
    Widget line(String key, IconData icon, String text) =>
        MeSignLine(icon, key: ValueKey<String>(key), child: Text(text));
    return Padding(
      key: const ValueKey('finances-coverage'),
      padding: const EdgeInsets.only(left: MeSpace.s4, top: MeSpace.s6, right: MeSpace.s4),
      child: DefaultTextStyle.merge(
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          spacing: MeSpace.s1,
          children: [
            for (final source in overview.answered)
              line(
                'finances-coverage-${_hostOf(source.origin) ?? 'home'}',
                Icons.cloud_done_outlined,
                answered(
                  _hostOf(source.origin) ?? l10n.financesCoverageHome,
                  source.installationId,
                  source.workspaceIds,
                ),
              ),
            for (final read in overview.hosts)
              if (read.status == FinanceHostStatus.answered)
                line(
                  'finances-coverage-host-${read.host.installationId}',
                  Icons.cloud_done_outlined,
                  answered(read.host.name, read.host.installationId, read.workspaceIds),
                )
              else if (read.status == FinanceHostStatus.reading)
                line(
                  'finances-coverage-reading-${read.host.installationId}',
                  Icons.cloud_sync_outlined,
                  l10n.financesCoverageReading(read.host.name),
                ),
            // #3878 — settled documents older than an answer's page are not
            // listed; what is owed is complete.
            if (overview.olderSettledLeftOut)
              line(
                'finances-coverage-older-settled',
                Icons.history_outlined,
                l10n.financesCoverageOlderSettled,
              ),
          ],
        ),
      ),
    );
  }
}

/// The host of an origin, or null for the personal home.
String? _hostOf(String? origin) {
  if (origin == null) return null;
  final host = Uri.tryParse(origin)?.host ?? '';
  return host.isEmpty ? origin : host;
}
