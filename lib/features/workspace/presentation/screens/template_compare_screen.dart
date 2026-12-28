// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/search_field.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/template_compare.dart';
import '../../domain/configuration_path.dart';
import '../../domain/template_capabilities.dart';
import '../../domain/template_inspection.dart';
import '../../domain/workspace_template.dart';
import '../configuration_path_words.dart';
import '../template_words.dart';
import '../widgets/workbook_export_dialog.dart';
import '../workbook_labels.dart';

/// #1660 — up to four shortlisted templates, side by side, from their
/// inspected settings (#1655/#1659): every field, not only what is on.
/// A value missing from a template is shown as missing, never as false;
/// money in different currencies is marked as not comparable. On a
/// narrow screen a baseline is compared with one chosen alternative,
/// from the same rows. Read-only: nothing here applies anything.
class TemplateCompareScreen extends ConsumerStatefulWidget {
  const TemplateCompareScreen({super.key, required this.templates});

  final List<WorkspaceTemplate> templates;

  @override
  ConsumerState<TemplateCompareScreen> createState() =>
      _TemplateCompareScreenState();
}

class _TemplateCompareScreenState extends ConsumerState<TemplateCompareScreen> {
  bool _differencesOnly = true;
  String _filter = '';
  int _baseline = 0;
  int _other = 1;
  bool _exporting = false;

  // #1661 — the same templates, as an offline workbook.
  Future<void> _export() async {
    setState(() => _exporting = true);
    ({String? path, bool cancelled})? result;
    final ok = await runGuarded(
      context,
      domain: 'templates',
      message: 'template workbook export failed',
      action: () async => result = await exportWorkbookWithProgress(
        context,
        ref.read(templateWorkbookExportProvider),
        [for (final t in widget.templates) t.id],
        now: ref.read(clockProvider).now(),
        labels: workbookLabels(context.l10n),
      ),
    );
    if (!mounted) return;
    setState(() => _exporting = false);
    if (ok) showWorkbookExportResult(context, result);
  }

  // content-fit: two templates are compared side by side only when both stay readable
  static const wideWidth = 720.0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ids = widget.templates.map((t) => t.id).join(',');
    final comparison = ref.watch(templateComparisonProvider(ids));
    return Scaffold(
      appBar: pageBar(context,
        title: l10n.compareTitle,
        actions: [
          IconButton(
            key: const ValueKey('compare-export'),
            tooltip: l10n.compareExport,
            icon: const Icon(Icons.table_view_outlined),
            onPressed: _exporting ? null : _export,
          ),
        ],
      ),
      body: comparison.when(
        loading: () => const LoadingView(),
        error: (e, _) => Padding(
          padding: AppSpacing.gutterAll,
          child: ReadFailureBanner(
            key: const ValueKey('compare-unavailable'),
            error: e,
            onRetry: () => ref.invalidate(templateComparisonProvider(ids)),
          ),
        ),
        data: (rows) => LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= wideWidth;
            final columns = wide
                ? [for (var i = 0; i < widget.templates.length; i++) i]
                : [_baseline, _other.clamp(0, widget.templates.length - 1)];
            final shown = [
              for (final r in rows)
                // The keys that tie the rows of a configuration together say nothing to a person.
                if (!r.cells.any((c) => isRowReference(c.value)) && (!_differencesOnly ||
                        r.difference != ComparisonDifference.same) &&
                    (_filter.isEmpty || _matches(l10n, r.path)))
                  r,
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: AppSpacing.gutterAll,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SegmentedButton<bool>(
                        key: const ValueKey('compare-mode'),
                        segments: [
                          ButtonSegment(
                            value: true,
                            label: Text(
                              l10n.compareDifferences,
                            ),
                          ),
                          ButtonSegment(
                            value: false,
                            label: Text(l10n.compareAll),
                          ),
                        ],
                        selected: {_differencesOnly},
                        onSelectionChanged: (v) =>
                            setState(() => _differencesOnly = v.first),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      AppSearchField(
                        key: const ValueKey('compare-search'),
                        hint: l10n.compareSearch,
                        onChanged: (v) =>
                            setState(() => _filter = foldForSearch(v.trim())),
                      ),
                      if (!wide && widget.templates.length > 2) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Expanded(
                              child: _picker(
                                key: 'compare-baseline',
                                value: _baseline,
                                onChanged: (i) => setState(() => _baseline = i),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: _picker(
                                key: 'compare-other',
                                value: _other,
                                onChanged: (i) => setState(() => _other = i),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        l10n.compareCount(
                              '${shown.length}',
                              '${rows.length}',
                            ),
                        key: const ValueKey('compare-count'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                _header(context, columns),
                const Divider(height: 1),
                Expanded(
                  child: shown.isEmpty
                      ? Center(
                          child: Text(
                            l10n.compareNothing,
                          ),
                        )
                      : ListView.separated(
                          key: const ValueKey('compare-rows'),
                          itemCount: shown.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, i) =>
                              _row(context, l10n, shown[i], columns),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Whether the value at [path] is searched for, by its words or by its technical name.
  bool _matches(AppLocalizations l10n, String path) {
    final words = configurationPathWords(l10n, ConfigurationPath.of(path));
    return foldForSearch('${words.part} ${words.row} ${words.field} $path').contains(_filter);
  }

  Widget _picker({
    required String key,
    required int value,
    required ValueChanged<int> onChanged,
  }) => AppCompactDropdown<int>(
    key: ValueKey(key),
    expanded: true,
    value: value,
    items: [for (var i = 0; i < widget.templates.length; i++) (i, templateName(context.l10n, widget.templates[i]))],
    onChanged: onChanged,
  );

  Widget _header(BuildContext context, List<int> columns) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.lg,
      vertical: AppSpacing.sm,
    ),
    child: Row(
      children: [
        const Expanded(flex: 3, child: SizedBox.shrink()),
        for (final c in columns)
          Expanded(
            flex: 2,
            child: Text(
              templateName(context.l10n, widget.templates[c]),
              style: Theme.of(context).textTheme.titleSmall,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
    ),
  );

  Widget _row(
    BuildContext context,
    AppLocalizations l10n,
    ComparisonRow r,
    List<int> columns,
  ) {
    final theme = Theme.of(context);
    final words = configurationPathWords(l10n, ConfigurationPath.of(r.path));
    return Padding(
      key: ValueKey('compare-row-${r.path}'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [words.part, if (words.row.isNotEmpty) words.row].join(' · '),
                  style: theme.textTheme.bodySmall,
                ),
                Text(words.field, style: theme.textTheme.bodyMedium),
                if (r.difference == ComparisonDifference.notComparable)
                  Text(
                    l10n.compareCurrencies,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
          for (final c in columns)
            Expanded(
              flex: 2,
              child: Text(
                comparisonCellText(l10n, r.cells[c]),
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}

/// A cell in words: its value, or why there is none — never "false"
/// for something the template does not say.
String comparisonCellText(AppLocalizations l10n, ComparisonCell c) =>
    switch (c.disposition) {
      TemplateFieldDisposition.present => switch (c.value) {
        true => l10n.compareYes,
        false => l10n.compareNo,
        null => '—',
        // #1660 — an empty value is a value, not a blank cell that reads
        // like a missing one; a map reads as its entries, in key order.
        final String v when v.trim().isEmpty => l10n.compareEmpty,
        final List<Object?> list when list.isEmpty =>
          l10n.compareEmpty,
        final Map<Object?, Object?> map when map.isEmpty =>
          l10n.compareEmpty,
        final List<Object?> list => list.join(', '),
        final Map<Object?, Object?> map => (map.entries.toList()
              ..sort((a, b) => '${a.key}'.compareTo('${b.key}')))
            .map((e) => '${e.key}: ${e.value}')
            .join(', '),
        final v => '$v',
      },
      TemplateFieldDisposition.absent => switch (c.absent) {
        TemplateAbsentMeaning.inherit =>
          l10n.compareInherits,
        TemplateAbsentMeaning.productDefault ||
        TemplateAbsentMeaning.registryDefault =>
          l10n.compareDefault,
        TemplateAbsentMeaning.required => l10n.compareLocal,
        _ => l10n.compareMissing,
      },
      TemplateFieldDisposition.unknown => l10n.compareUnknown,
      _ => l10n.compareNotCarried,
    };
