// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4731 T3 -- the installation's operator's Diagnostics page, reached from My spaces: the error reports the apps sent
// (#4416), and where the forms' time goes (1127): every form opened in the window, the slowest first, how often and how
// long it took to show; the longest tasks; and for one form, the parts it waited for and its longest waits; how full the server is; and how its jobs run. The server
// refuses anyone else; what is shown is what the apps sent, cleaned twice.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/app_tab_bar.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/instance_trace_timings.dart';
import '../../workspace/providers/instance_providers.dart';
import 'widgets/instance_businesses.dart';
import 'widgets/instance_error_reports.dart';
import 'widgets/instance_jobs.dart';

/// The windows the operator reads, in hours: a day, a week, the two weeks the timings are kept by default.
const _windows = [24, 168, 336];

/// The page: its four tabs, each with a list of its own.
class DiagnosticsScreen extends StatelessWidget {
  const DiagnosticsScreen({this.businesses = false, super.key});

  /// Whether the page opens at the businesses and the other servers, where a line of What needs you leads.
  final bool businesses;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return DefaultTabController(
      length: 4,
      initialIndex: businesses ? 2 : 0,
      child: Scaffold(
        appBar: pageBar(
          context,
          title: l10n.diagnosticsTitle,
          actions: [
            HelpDot(
              l10n.diagnosticsTitle,
              anchor: HelpAnchor.advancedDiagnostics,
            ),
          ],
          bottom: AppTabBar.bottom(
            context,
            tabs: [
              AppTab(l10n.diagnosticsErrorsTab, key: const ValueKey('diagnostics-tab-errors')),
              AppTab(l10n.diagnosticsPerformanceTab, key: const ValueKey('diagnostics-tab-performance')),
              AppTab(l10n.instanceBusinessesTab, key: const ValueKey('diagnostics-tab-businesses')),
              AppTab(l10n.instanceJobsTab, key: const ValueKey('diagnostics-tab-jobs')),
            ],
          ),
        ),
        body: const TabBarView(
          children: [InstanceErrorReportsList(), _Performance(), InstanceBusinessesTab(), InstanceJobsTab()],
        ),
      ),
    );
  }
}

/// A duration in milliseconds, in words.
String _ms(AppLocalizations l10n, int ms) => l10n.diagnosticsMs(ms);

/// What a span measured, in words; a kind this app does not know has none.
String? _kind(AppLocalizations l10n, TimingKind kind) => switch (kind) {
  TimingKind.screen => l10n.diagnosticsKindScreen,
  TimingKind.provider => l10n.diagnosticsKindProvider,
  TimingKind.rpc => l10n.diagnosticsKindRpc,
  TimingKind.task => l10n.diagnosticsKindTask,
  TimingKind.frame => l10n.diagnosticsKindFrame,
  TimingKind.unknown => null,
};

/// A span's title: its kind in words and its name, whichever it has.
String _title(AppLocalizations l10n, TimingKind kind, String label) => [
  _kind(l10n, kind),
  label,
].whereType<String>().where((t) => t.isNotEmpty).join(' · ');

/// A part's line: how often, how long in all, the slow case, the longest.
String _partLine(AppLocalizations l10n, TimingPart p) =>
    l10n.diagnosticsPartLine(
      l10n.diagnosticsTimes(p.count),
      _ms(l10n, p.totalMs),
      _ms(l10n, p.p95Ms),
      _ms(l10n, p.maxMs),
    );

class _Performance extends ConsumerStatefulWidget {
  const _Performance();

  @override
  ConsumerState<_Performance> createState() => _PerformanceState();
}

class _PerformanceState extends ConsumerState<_Performance> {
  int _hours = _windows[1];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListView(
      padding: AppSpacing.lgAll,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            for (final h in _windows)
              ChoiceChip(
                key: ValueKey('diagnostics-window-$h'),
                label: Text(l10n.diagnosticsWindow(h)),
                selected: _hours == h,
                onSelected: (_) => setState(() => _hours = h),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        AsyncReadBody<TimingOverview>.part(
          value: ref.watch(instanceTimingOverviewProvider(_hours)),
          onRetry: () => ref.invalidate(instanceTimingOverviewProvider(_hours)),
          data: (o) => _Overview(overview: o, hours: _hours),
        ),
      ],
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.overview, required this.hours});

  final TimingOverview overview;
  final int hours;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (overview.forms.isEmpty) {
      return Text(
        l10n.diagnosticsNone,
        key: const ValueKey('diagnostics-none'),
      );
    }
    final title = Theme.of(context).textTheme.titleSmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.diagnosticsForms, style: title),
        for (final f in overview.forms)
          ListTile(
            key: ValueKey('diagnostics-form-${f.route}'),
            title: Text(f.route),
            subtitle: Text(
              l10n.diagnosticsFormLine(
                l10n.diagnosticsOpened(f.opened),
                _ms(l10n, f.p50Ms),
                _ms(l10n, f.p95Ms),
              ),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showAppSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => _Breakdown(route: f.route, hours: hours),
            ),
          ),
        if (overview.longestTasks.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Text(l10n.diagnosticsLongestTasks, style: title),
          for (final t in overview.longestTasks)
            ListTile(
              title: Text(_title(l10n, t.kind, t.label)),
              subtitle: Text('${t.route}\n${_partLine(l10n, t)}'),
            ),
        ],
      ],
    );
  }
}

class _Breakdown extends ConsumerWidget {
  const _Breakdown({required this.route, required this.hours});

  final String route;
  final int hours;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final q = (route: route, hours: hours);
    final title = Theme.of(context).textTheme.titleSmall;
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: AppSpacing.lgAll,
        children: [
          Text(route, style: Theme.of(context).textTheme.titleMedium),
          AsyncReadBody<FormBreakdown>.part(
            value: ref.watch(instanceFormBreakdownProvider(q)),
            onRetry: () => ref.invalidate(instanceFormBreakdownProvider(q)),
            data: (b) => Column(
              key: const ValueKey('diagnostics-breakdown'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: AppSpacing.sm),
                Text(l10n.diagnosticsWhereTimeWent, style: title),
                for (final p in b.parts)
                  ListTile(
                    title: Text(_title(l10n, p.kind, p.label)),
                    subtitle: Text(_partLine(l10n, p)),
                  ),
                if (b.longest.isNotEmpty) ...[
                  Text(l10n.diagnosticsLongestSpans, style: title),
                  for (final s in b.longest)
                    ListTile(
                      title: Text(_title(l10n, s.kind, s.label)),
                      subtitle: Text(
                        l10n.diagnosticsSpanLine(
                          _ms(l10n, s.durationMs),
                          _ms(l10n, s.startedMs),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
