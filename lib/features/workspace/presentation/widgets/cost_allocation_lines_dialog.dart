// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5208 — the cost lines behind each amount of the cost allocation card:
// every resource and every site of the months, and, opened, the shares that
// make its amount, each with its document, its line and the rule revision
// that spread it (or the place the line names). Read only, under the same
// right as the figure; the sites are never added to the resources.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/places/plan_places.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/cost_allocation_rules.dart';
import '../../providers/cost_allocation_providers.dart';
import '../../providers/workspace_providers.dart';
import 'bi_module_section.dart';

/// The card's way to the lines behind its amounts, when it has any.
class CostAllocationLinesButton extends StatelessWidget {
  const CostAllocationLinesButton({required this.kpi, super.key});

  final CostAllocationKpi kpi;

  @override
  Widget build(BuildContext context) {
    if (kpi.resources.isEmpty && kpi.sites.isEmpty) {
      return const SizedBox.shrink();
    }
    return TextButton.icon(
      key: const ValueKey('allocation-lines'),
      icon: const Icon(Icons.receipt_long_outlined),
      label: Text(context.l10n.allocationLinesButton),
      onPressed: () => showAppDialog<void>(
        context: context,
        builder: (_) => CostAllocationLinesDialog(kpi: kpi),
      ),
    );
  }
}

/// Each resource and site of [kpi]; opening one reads its lines.
class CostAllocationLinesDialog extends ConsumerWidget {
  const CostAllocationLinesDialog({required this.kpi, super.key});

  final CostAllocationKpi kpi;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final locale = appFormatOf(context).locale;
    String cell(int? v) => biMoneyCell(v, locale, kpi.currency);
    Widget tile(String kind, String id, String title, String subtitle) =>
        ExpansionTile(
          key: ValueKey('allocation-lines-$kind-$id'),
          tilePadding: EdgeInsets.zero,
          title: Text(title),
          subtitle: Text(subtitle),
          children: [
            if (workspace != null)
              _Lines(
                workspaceId: workspace.id,
                kpi: kpi,
                resourceKind: kind,
                resourceId: id,
              ),
          ],
        );
    return AlertDialog(
      title: Text(l10n.allocationLinesTitle),
      content: SizedBox(
        width: 520,
        child: kpi.resources.isEmpty && kpi.sites.isEmpty
            ? Text(
                l10n.allocationLinesEmpty,
                key: const ValueKey('allocation-lines-empty'),
              )
            : ListView(
                shrinkWrap: true,
                children: [
                  if (kpi.resources.isNotEmpty)
                    _Heading(l10n.allocationResourcesHeading),
                  for (final r in kpi.resources)
                    tile(
                      r.resourceKind,
                      r.resourceId,
                      r.name.isEmpty ? r.resourceKind : r.name,
                      cell(r.allocatedMinor),
                    ),
                  if (kpi.sites.isNotEmpty)
                    _Heading(l10n.allocationSitesHeading),
                  for (final s in kpi.sites)
                    tile(
                      'site',
                      s.siteId,
                      s.name,
                      l10n.allocationSiteSummary(
                        cell(s.placedMinor),
                        cell(s.resourcesMinor),
                      ),
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('allocation-lines-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: Theme.of(context).textTheme.titleSmall);
}

/// The shares behind one resource's or one site's amount.
class _Lines extends ConsumerWidget {
  const _Lines({
    required this.workspaceId,
    required this.kpi,
    required this.resourceKind,
    required this.resourceId,
  });

  final String workspaceId;
  final CostAllocationKpi kpi;
  final String resourceKind;
  final String resourceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final provider = costAllocationLinesProvider(
      workspaceId,
      kpi.fromMonth,
      kpi.toMonth,
      resourceKind,
      resourceId,
    );
    String how(CostAllocationLine line) => switch (line.outcome) {
      // no room of the site took it
      AllocationOutcome.rule when line.resourceKind == PlaceKind.site.name => l10n.allocationLineRuleOnSite(
        line.basis,
        '${line.revision ?? ''}',
      ),
      AllocationOutcome.rule => l10n.allocationLineByRule(
        line.basis,
        '${line.revision ?? ''}',
      ),
      AllocationOutcome.placed => l10n.allocationLinePlaced,
      AllocationOutcome.site => l10n.allocationLineOnSite,
      AllocationOutcome.unknown => '',
    };
    return switch (ref.watch(provider)) {
      AsyncData(:final value) => Column(
        children: [
          for (final line in value.lines)
            ListTile(
              key: ValueKey(
                'allocation-line-${line.purchaseLineId}-${line.resourceId}',
              ),
              dense: true,
              title: Text(
                [
                  if (line.reference.isNotEmpty) line.reference,
                  line.description,
                  format.dates(DateShape.date).format(line.dated),
                ].join(' · '),
              ),
              subtitle: Text(how(line)),
              trailing: Text(
                biMoneyCell(line.shareMinor, format.locale, value.currency),
              ),
            ),
          if (value.truncated)
            Text(
              l10n.allocationLinesTruncated(value.lineCount),
              key: const ValueKey('allocation-lines-truncated'),
            ),
        ],
      ),
      AsyncError(:final error) => ReadFailureBanner(
        error: error,
        onRetry: () => ref.invalidate(provider),
      ),
      _ => const LinearProgressIndicator(),
    };
  }
}
