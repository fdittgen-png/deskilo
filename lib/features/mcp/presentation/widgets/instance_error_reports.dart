// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4416 — the error reports the apps sent to this installation, for its
// operator (the server refuses anyone else, 0956): newest first, each with its
// name, kind, code, app version, platform and time, and its stack as the app
// redacted it. Read only; a business member never reaches it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/help_row.dart';
import '../../../../core/ui/kit/search_field.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/instance_trace_report.dart';
import '../../../workspace/providers/instance_providers.dart';

/// The console's row that opens the reports.
class InstanceErrorReportsTile extends StatelessWidget {
  const InstanceErrorReportsTile({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return HelpRow(
      key: const ValueKey('instance-error-reports'),
      leading: const Icon(Icons.bug_report_outlined),
      title: l10n.instanceErrorReports,
      subtitle: Text(l10n.instanceErrorReportsHint),
      topic: l10n.instanceErrorReports,
      anchor: HelpAnchor.advancedErrorReports,
      trailing: const Icon(Icons.chevron_right),
      onTap: () => showAppSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => const SafeArea(child: InstanceErrorReportsList()),
      ),
    );
  }
}

/// #4416, #4731 — the error reports, newest first, a page at a time: in the sheet above and on the Diagnostics page.
class InstanceErrorReportsList extends ConsumerStatefulWidget {
  const InstanceErrorReportsList({super.key});

  @override
  ConsumerState<InstanceErrorReportsList> createState() => _ErrorReportsListState();
}

class _ErrorReportsListState extends ConsumerState<InstanceErrorReportsList> {
  /// The pages read so far, each by the instant its reports are older than.
  final _pages = <DateTime?>[null];

  /// The number that is looked for, once it is whole; null shows every report.
  String? _number;

  /// What is typed, as the numbers are written; a part of a number looks for nothing.
  void _look(String typed) {
    final number = typed.trim().toLowerCase();
    setState(() => _number = RegExp(r'^[a-z0-9]{8}$').hasMatch(number) ? number : null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final children = <Widget>[
      Text(
        l10n.instanceErrorReports,
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: AppSpacing.sm),
      AppSearchField(
        fieldKey: const ValueKey('instance-error-reports-number'),
        label: l10n.instanceErrorReportFind,
        helper: l10n.instanceErrorReportFindHint,
        onChanged: _look,
      ),
      const SizedBox(height: AppSpacing.sm),
      if (_number case final number?) _OfNumber(number: number) else ..._all(l10n),
    ];
    return ListView(
      shrinkWrap: true,
      padding: AppSpacing.lgAll,
      children: children,
    );
  }

  /// Every report, a page at a time, or why a page is not there.
  List<Widget> _all(AppLocalizations l10n) {
    final children = <Widget>[];
    List<InstanceTraceReport>? last;
    for (final before in _pages) {
      final provider = instanceTraceReportsProvider(before);
      switch (ref.watch(provider)) {
        case AsyncData(:final value):
          children.addAll([for (final r in value) _ReportTile(report: r)]);
          last = value;
        case AsyncError(:final error):
          children.add(
            ReadFailureBanner(
              error: error,
              onRetry: () => ref.invalidate(provider),
            ),
          );
          last = null;
        default:
          children.add(const LoadingView());
          last = null;
      }
    }
    if (_pages.length == 1 && last != null && last.isEmpty) {
      children.add(
        Text(
          l10n.instanceErrorReportsNone,
          key: const ValueKey('instance-error-reports-none'),
        ),
      );
    }
    if (last != null && last.length == traceReportsPageSize) {
      final oldest = last.last.reportedAt;
      children.add(
        TextButton(
          key: const ValueKey('instance-error-reports-older'),
          onPressed: () => setState(() => _pages.add(oldest)),
          child: Text(l10n.instanceErrorReportsOlder),
        ),
      );
    }
    return children;
  }
}

/// The reports of one number, or that there is none.
class _OfNumber extends ConsumerWidget {
  const _OfNumber({required this.number});

  final String number;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = instanceTraceReportsOfNumberProvider(number);
    return switch (ref.watch(provider)) {
      AsyncData(:final value) when value.isEmpty => Text(
        context.l10n.instanceErrorReportNoneOfNumber,
        key: const ValueKey('instance-error-reports-none-of-number'),
      ),
      AsyncData(:final value) => Column(children: [for (final r in value) _ReportTile(report: r)]),
      AsyncError(:final error) => ReadFailureBanner(error: error, onRetry: () => ref.invalidate(provider)),
      _ => const LoadingView(),
    };
  }
}

/// One report: what failed, which kind of error, which app, when; opened, its redacted stack. A report without a name
/// of what failed has the kind of the error as its title.
class _ReportTile extends StatelessWidget {
  const _ReportTile({required this.report});

  final InstanceTraceReport report;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final r = report;
    final facts = l10n.instanceErrorReportFacts(
      r.appVersion,
      r.platform,
      appFormatOf(context).dateTime(r.reportedAt),
    );
    return ExpansionTile(
      key: ValueKey('instance-error-report-${r.id}'),
      tilePadding: EdgeInsets.zero,
      title: Text(r.source ?? r.failureType),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (r.source != null) Text(r.failureType),
          Text(facts),
          if (r.failureCode case final code?)
            Text(l10n.instanceErrorReportCode(code)),
          if (r.supportNumber case final number?) Text(l10n.failureSupportNumber(number)),
        ],
      ),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.instanceErrorReportStack,
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: AppSpacing.xs),
        SelectableText(
          r.stack,
          key: ValueKey('instance-error-report-stack-${r.id}'),
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
    );
  }
}
